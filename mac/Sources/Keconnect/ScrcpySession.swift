import Foundation
import Network
import KeconnectCore

/// Satu sesi scrcpy-server di HP: push server, tunnel `adb reverse`, jalankan, terima socket video (dan control).
@MainActor
final class ScrcpySession: ObservableObject {
    @Published private(set) var status = ""
    @Published private(set) var running = false
    let renderer = VideoRenderer()
    var onVideoSize: ((Int, Int) -> Void)?
    var onStop: (() -> Void)?

    private let adb: ADBService
    private let serial: String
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

    init(adb: ADBService, serial: String) {
        self.adb = adb
        self.serial = serial
    }

    func start() async {
        running = true
        status = "Menyiapkan…"
        guard let jar = Bundle.main.path(forResource: "scrcpy-server", ofType: nil),
              let version = try? String(contentsOfFile: Bundle.main.path(forResource: "scrcpy-version", ofType: nil) ?? "", encoding: .utf8)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        else { return fail("File scrcpy-server tidak ada di dalam aplikasi. Jalankan ./scripts/fetch-deps.sh lalu build ulang.") }

        guard await adb.run(["-s", serial, "push", jar, "/data/local/tmp/scrcpy-server.jar"]).ok
        else { return fail("Gagal mengirim mesin mirroring ke HP. Cek kabel.") }

        guard let port = await listen() else { return fail("Gagal membuka koneksi di Mac.") }
        // shortcut: tanpa fallback `adb forward`; tambahkan bila ada HP yang menolak reverse.
        guard await adb.run(["-s", serial, "reverse", "localabstract:scrcpy_\(scid)", "tcp:\(port)"]).ok
        else { return fail("Gagal membuat jalur ke HP (adb reverse).") }
        guard running else { return }  // dihentikan saat menyiapkan

        server = adb.spawn(["-s", serial, "shell",
            "CLASSPATH=/data/local/tmp/scrcpy-server.jar", "app_process", "/", "com.genymobile.scrcpy.Server", version,
            "scid=\(scid)", "log_level=info", "video_codec=h264", "audio=false", "control=true",
            "max_size=1920", "video_bit_rate=8000000", "max_fps=60", "clipboard_autosync=true"],
            onLine: { [weak self] line in
                log.info("server: \(line, privacy: .public)")
                guard let message = friendlyServerError(line) else { return }
                DispatchQueue.main.async { self?.status = message }
            },
            onExit: { [weak self] in
                DispatchQueue.main.async { self?.stop() }
            })
        if server == nil { return fail("Gagal menjalankan mesin mirroring.") }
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
        Task { [adb, serial, scid] in _ = await adb.run(["-s", serial, "reverse", "--remove", "localabstract:scrcpy_\(scid)"]) }
        if status.hasPrefix("Terhubung") || status.hasPrefix("Menunggu") { status = "" }
        log.info("Sesi mirroring dihentikan")
        onStop?()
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

    /// Mac yang listen (127.0.0.1, port acak). Server di HP menyambung: socket pertama video, kedua control.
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

    private func accept(_ connection: NWConnection) {
        connections.append(connection)
        connection.start(queue: queue)
        if connections.count == 1 {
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

    /// Kirim pesan ke socket control (socket kedua). Diabaikan bila belum tersambung.
    func send(_ data: Data) {
        guard running, connections.count > 1 else { return }
        connections[1].send(content: data, completion: .contentProcessed { _ in })
    }

    private nonisolated func receive(_ connection: NWConnection, onData: @escaping (Data) -> Void) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { [weak self] data, _, isComplete, error in
            if let data, !data.isEmpty { onData(data) }
            if isComplete || error != nil {
                DispatchQueue.main.async { self?.stop() }
                return
            }
            self?.receive(connection, onData: onData)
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
