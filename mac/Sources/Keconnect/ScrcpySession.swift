import Foundation
import Network
import KeconnectCore

/// Satu sesi scrcpy-server di HP: push server, tunnel `adb reverse`, jalankan, terima socket video, audio (opsional), control.
/// `video: false` = mode latar tanpa jendela: hanya socket control, untuk clipboard bersama.
@MainActor
final class ScrcpySession: ObservableObject {
    @Published private(set) var status = ""
    @Published private(set) var running = false
    /// Sesi berhenti karena sambungan ke HP putus (kabel dicabut, Wi-Fi hilang), bukan karena ditutup.
    private(set) var lostConnection = false
    let renderer = VideoRenderer()
    private let player = AudioPlayer()
    var onVideoSize: ((Int, Int) -> Void)?
    var onStop: (() -> Void)?
    var onClipboard: ((String) -> Void)?

    let adb: ADBService
    let serial: String
    /// Suara dialirkan ke Mac. Mode bawaan scrcpy membisukan speaker HP selama sesi berjalan.
    let audio: Bool
    let video: Bool
    /// Argumen kamera (`video_source=camera`, …) = sesi kamera: tanpa suara dan tanpa kontrol.
    let camera: [String]?
    private let scid = String(format: "%08x", UInt32.random(in: 0..<0x7fff_ffff))
    private let queue = DispatchQueue(label: "com.keconnect.scrcpy", qos: .userInteractive)
    private var listener: NWListener?
    private var connections: [NWConnection] = []
    private var server: Process?
    private var timer: Timer?

    private var size = ""
    private var codec = ""
    private var framesThisSecond = 0
    private var lastTick = Date()

    init(adb: ADBService, serial: String, audio: Bool, video: Bool = true, camera: [String]? = nil) {
        self.adb = adb
        self.serial = serial
        self.audio = audio && video && camera == nil
        self.video = video || camera != nil
        self.camera = camera
    }

    /// Mulai sesi. `running` langsung true (sebelum kerja async), agar pemanggil yang datang bersamaan
    /// tidak ikut memulai sesi kedua: dua server di HP = video dobel (lag) dan saling berebut suara.
    func start() {
        running = true
        Task { await run() }
    }

    private func run() async {
        status = "Menyiapkan…"
        guard let jar = Bundle.main.path(forResource: "scrcpy-server", ofType: nil),
              let version = try? String(contentsOfFile: Bundle.main.path(forResource: "scrcpy-version", ofType: nil) ?? "", encoding: .utf8)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        else { return fail("Ada bagian Keconnect yang hilang. Pasang ulang Keconnect.") }

        // Server sisa (Mac sleep, Wi-Fi putus, aplikasi ditutup paksa) bisa tetap hidup di HP dan merebut suara/layar
        // → bersihkan dulu. Sesi layar/latar dan sesi kamera boleh jalan bersamaan, jadi masing-masing hanya membersihkan
        // jenisnya sendiri. "[c]" agar pola tidak cocok dengan perintah shell ini sendiri. CleanUp scrcpy dibiarkan (setelan HP pulih).
        _ = await adb.run(["-s", serial, "shell", camera != nil ? "pkill -f 'video_source=[c]amera'" :
            "for p in $(pgrep -f 'com.genymobile.scrcpy.[S]erver'); do tr '\\0' ' ' < /proc/$p/cmdline | grep -q 'video_source=camera' || kill $p; done"])
        guard await adb.run(["-s", serial, "push", jar, "/data/local/tmp/scrcpy-server.jar"]).ok
        else { return fail("Gagal mengirim data ke HP. Cek kabel atau Wi-Fi, lalu coba lagi.") }

        if audio {
            // Selama suara dialirkan, volume musik HP berlaku untuk jalur ke Mac (remote_submix, 0x8000) dan bawaannya
            // rendah → suara pelan. Set jalur itu saja ke maksimal; volume speaker HP tidak berubah. Gagal = diabaikan.
            _ = await adb.run(["-s", serial, "shell",
                "cmd audio set-device-volume 3 $(cmd audio get-max-volume 3 | grep -oE '[0-9]+$') 32768"])
        }
        guard let port = await listen() else { return fail("Mac belum bisa menyiapkan sambungan. Tutup lalu buka lagi Keconnect.") }
        // shortcut: tanpa fallback `adb forward`; tambahkan bila ada HP yang menolak reverse.
        guard await adb.run(["-s", serial, "reverse", "localabstract:scrcpy_\(scid)", "tcp:\(port)"]).ok
        else { return fail("Mac belum bisa tersambung ke HP. Cabut lalu colok lagi kabelnya (atau cek Wi-Fi), lalu coba lagi.") }
        guard running else { return }  // dihentikan saat menyiapkan

        server = adb.spawn(["-s", serial, "shell",
            "CLASSPATH=/data/local/tmp/scrcpy-server.jar", "app_process", "/", "com.genymobile.scrcpy.Server", version,
            "scid=\(scid)", "log_level=info"]
            + (camera.map { ["control=false", "audio=false", "video_codec=h264"] + $0 } ?? ["control=true", "clipboard_autosync=true"])
            + (camera != nil ? [] : video ? ["video_codec=h264", "audio=\(audio)", "audio_codec=aac"]
                     // Wi-Fi (Otomatis): video lebih ringan, karena video dan suara lewat satu jalur adb.
                     + MirrorQuality.current.serverArgs(wireless: DeviceEntry(serial: serial, state: "").isWireless)
                     // Latar: tanpa layar/suara, tanpa nama perangkat di socket control, dan jangan menyalakan layar HP.
                     : ["video=false", "audio=false", "send_device_meta=false", "power_on=false"]),
            onLine: { [weak self] line in
                log.info("server: \(line, privacy: .public)")
                guard let message = friendlyServerError(line) else { return }
                DispatchQueue.main.async { self?.status = message }
            },
            onExit: { [weak self] in
                DispatchQueue.main.async { self?.connectionLost() }
            })
        if server == nil { return fail("Layar HP belum bisa dibuka. Buka kunci HP, lalu coba lagi.") }
        guard video else { return }
        status = "Menunggu layar HP…"

        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)  // .common: tetap jalan saat menu terbuka
        self.timer = timer
    }

    func stop() {
        guard running else { return }
        running = false
        timer?.invalidate()
        server?.terminate()
        connections.forEach { $0.cancel() }
        listener?.cancel()
        queue.async { [player] in player.stop() }  // di antrean socket, sama dengan enqueue
        Task { [adb, serial, scid] in _ = await adb.run(["-s", serial, "reverse", "--remove", "localabstract:scrcpy_\(scid)"]) }
        if status.hasPrefix("Terhubung") || status.hasPrefix("Menunggu") { status = "" }
        log.info("Sesi mirroring dihentikan")
        onStop?()
    }

    private func connectionLost() {
        if running { lostConnection = true }
        stop()
    }

    private func fail(_ message: String) {
        log.error("\(message, privacy: .public)")
        stop()
        status = message
    }

    private func tick() {
        guard !size.isEmpty else { return }
        let fps = Int((Double(framesThisSecond) / max(Date().timeIntervalSince(lastTick), 1)).rounded())
        lastTick = Date()
        log.info("Terhubung: \(self.size, privacy: .public), \(self.codec, privacy: .public), \(fps) fps diterima")
        // fps hanya di log: mengubah teks menu tiap detik membuat menu digambar ulang dan submenu tertutup sendiri.
        let text = "Terhubung: \(size), \(codec)"
        if status != text { status = text }
        framesThisSecond = 0
    }

    /// Mac yang listen (127.0.0.1, port acak). Server di HP menyambung: video, audio, lalu control.
    private func listen() async -> UInt16? {
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true  // kirim pesan sentuh/scroll kecil seketika, jangan ditahan (Nagle) → tidak ngelag
        let params = NWParameters(tls: nil, tcp: tcp)
        params.requiredLocalEndpoint = NWEndpoint.hostPort(host: "127.0.0.1", port: .any)
        guard let listener = try? NWListener(using: params) else { return nil }
        self.listener = listener
        listener.newConnectionHandler = { [weak self] connection in
            DispatchQueue.main.async { self?.accept(connection) }
        }
        return await withCheckedContinuation { continuation in
            // Handler dilepas setelah resume agar continuation hanya dilanjutkan sekali (semua di queue serial yang sama).
            listener.stateUpdateHandler = { [weak listener] state in
                switch state {
                case .ready: listener?.stateUpdateHandler = nil; continuation.resume(returning: listener?.port?.rawValue)
                case .failed, .cancelled: listener?.stateUpdateHandler = nil; continuation.resume(returning: nil)
                default: break
                }
            }
            listener.start(queue: queue)
        }
    }

    /// Urutan socket dari HP: video → audio → control (yang nonaktif dilewati).
    private var controlIndex: Int { camera != nil ? Int.max : (video ? 1 : 0) + (audio ? 1 : 0) }

    private func accept(_ connection: NWConnection) {
        connections.append(connection)
        connection.start(queue: queue)
        if connections.count - 1 == controlIndex {
            var parser = DeviceMessageParser()
            receive(connection) { [weak self] data in
                let texts = parser.feed(data)
                if !texts.isEmpty { DispatchQueue.main.async { texts.forEach { self?.onClipboard?($0) } } }
            }
        } else if connections.count == 2 && audio {
            var parser = VideoStreamParser(deviceName: false)
            let player = player
            // Socket audio boleh tertutup sendiri (HP tidak mendukung suara) tanpa menghentikan mirroring.
            receive(connection, stopOnClose: false) { data in
                for event in parser.feed(data) {
                    switch event {
                    case .packet(let config, _, _, let payload): player.enqueue(config: config, data: payload)
                    case .codec(VideoCodecID.disabled), .codec(VideoCodecID.error):
                        log.info("HP tidak mengirim suara (butuh Android 11+)")
                    default: break
                    }
                }
            }
        } else if connections.count == 1 {
            var parser = VideoStreamParser()
            let renderer = renderer
            receive(connection) { [weak self] data in
                let events = parser.feed(data)
                // Dekode langsung di antrean socket, bukan di main thread, agar video tetap mulus.
                for case .packet(let config, _, _, let payload) in events {
                    renderer.enqueue(config: config, data: payload)
                }
                DispatchQueue.main.async { self?.handle(events) }
            }
        }
    }

    /// Kirim pesan ke socket control. Diabaikan bila belum tersambung.
    func send(_ data: Data) {
        guard running, camera == nil, connections.count > controlIndex else { return }
        connections[controlIndex].send(content: data, completion: .contentProcessed { _ in })
    }

    private nonisolated func receive(_ connection: NWConnection, stopOnClose: Bool = true, onData: @escaping (Data) -> Void) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { [weak self] data, _, isComplete, error in
            if let data, !data.isEmpty { onData(data) }
            if isComplete || error != nil {
                if stopOnClose { DispatchQueue.main.async { self?.connectionLost() } }
                return
            }
            self?.receive(connection, stopOnClose: stopOnClose, onData: onData)
        }
    }

    private func handle(_ events: [VideoEvent]) {
        for event in events {
            switch event {
            case .deviceName(let name): log.info("Perangkat: \(name, privacy: .public)")
            case .codec(let id): codec = VideoCodecID.name(id)
            case .session(let w, let h): size = "\(w)×\(h)"; onVideoSize?(w, h); tick()
            case .packet(let config, _, _, _): if !config { framesThisSecond += 1 }
            }
        }
    }
}
