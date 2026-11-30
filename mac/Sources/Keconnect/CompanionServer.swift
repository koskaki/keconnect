import AppKit
import KeconnectCore
import Network

/// Sambungan ke aplikasi Keconnect di HP: server 127.0.0.1:27200 (HP masuk lewat `adb reverse`), JSON per baris.
/// Setiap HP tersambung: pasang/perbarui APK pendamping, kecualikan dari penghemat baterai, jalankan layanannya dengan token.
@MainActor
final class CompanionServer: ObservableObject {
    static let port: UInt16 = 27200
    static let package = "com.keconnect.android"
    private static let tokensKey = "companionTokens"

    /// id HP (ro.serialno) yang aplikasinya sedang tersambung.
    @Published private(set) var active: Set<String> = []
    /// id HP → keterangan penyiapan ("memasang…", "gagal memasang: …").
    @Published private(set) var setup: [String: String] = [:]
    /// Serial adb → id HP. Serial Wi-Fi (ip:5555) dan USB menunjuk ke HP yang sama.
    @Published private(set) var hardwareID: [String: String] = [:]
    /// id HP yang sedang dibunyikan dari Mac.
    @Published private(set) var ringing: Set<String> = []

    private let devices: DeviceManager
    private var listener: NWListener?
    private var connections: [ObjectIdentifier: Connection] = [:]
    private var prepared: Set<String> = []
    private var phonesWatch: Any?
    private var pingTimer: Timer?

    private var tokens: [String: String] {
        get { UserDefaults.standard.dictionary(forKey: Self.tokensKey) as? [String: String] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: Self.tokensKey) }
    }

    private let notifications: PhoneNotifications
    /// Perintah `mac.set` dari HP (lihat PhoneRemote), dan HP baru tersambung (kirim keadaan Mac).
    var onCommand: ([String: Any]) -> Void = { _ in }
    var onPhoneConnected: () -> Void = {}
    private let shares = ShareReceiver()

    init(devices: DeviceManager, notifications: PhoneNotifications) {
        self.devices = devices
        self.notifications = notifications
        startListener()
        notifications.send = { [weak self] phone, message in
            self?.connections.values.first { $0.phoneID == phone }?.send(message)
        }
        phonesWatch = devices.$phones.sink { [weak self] phones in
            DispatchQueue.main.async { self?.phonesChanged(phones) }
        }
        let timer = Timer(timeInterval: 20, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.connections.values.filter(\.authed).forEach { $0.send(["type": "ping"]) } }
        }
        RunLoop.main.add(timer, forMode: .common)
        pingTimer = timer
    }

    func statusText(serial: String) -> String {
        guard let id = hardwareID[serial] else { return "Aplikasi HP: memeriksa…" }
        if active.contains(id) { return "Aplikasi HP: aktif" }
        return "Aplikasi HP: \(setup[id] ?? "menyambung…")"
    }

    // MARK: Penyiapan lewat adb

    private func phonesChanged(_ phones: [Phone]) {
        // Hanya HP utama (urutan pertama): notifikasi dan aksi dari satu HP saja.
        let main = phones.first { $0.state == "device" }?.phoneID
        let ready = Set(phones.filter { $0.state == "device" && $0.phoneID == main }.map(\.serial))
        prepared.formIntersection(ready)  // HP yang hilang disiapkan ulang saat muncul lagi (reverse ikut jalurnya)
        for serial in ready.subtracting(prepared) {
            prepared.insert(serial)
            Task { await prepare(serial) }
        }
    }

    private func prepare(_ serial: String) async {
        let adb = devices.adb
        let shell = { (command: String) in await adb.run(["-s", serial, "shell", command]) }
        let hw = await shell("getprop ro.serialno").output.trimmingCharacters(in: .whitespacesAndNewlines)
        let id = hw.isEmpty ? serial : hw
        hardwareID[serial] = id
        let token = tokens[id] ?? UUID().uuidString
        tokens[id] = token

        guard await adb.run(["-s", serial, "reverse", "tcp:\(Self.port)", "tcp:\(Self.port)"]).ok else {
            setup[id] = "belum tersambung, dicoba lagi"
            retryLater(serial)
            return
        }
        // Tepat setelah tersambung, adb kadang masih "offline": jangan anggap belum terpasang, coba lagi nanti.
        let dumpsys = await shell("dumpsys package \(Self.package)")
        guard dumpsys.ok else { retryLater(serial); return }
        let installed = installedVersionCode(fromDumpsys: dumpsys.output)
        let apk = Bundle.main.path(forResource: "Keconnect-companion", ofType: "apk")
        let bundled = Bundle.main.path(forResource: "companion-version", ofType: nil)
            .flatMap { try? String(contentsOfFile: $0, encoding: .utf8) }
            .flatMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
        if let apk, let bundled, (installed ?? 0) < bundled {
            setup[id] = installed == nil ? "memasang… (cek layar HP)" : "memperbarui… (cek layar HP)"
            log.info("Memasang aplikasi pendamping v\(bundled) (di HP: \(installed ?? 0))")
            if let error = installError(await adb.run(["-s", serial, "install", "-r", apk]).output) {
                setup[id] = "gagal memasang: \(error)"
                retryLater(serial)
                return
            }
        } else if installed == nil {
            setup[id] = "belum terpasang"
            return
        }
        setup[id] = "menyambung…"
        _ = await shell("dumpsys deviceidle whitelist +\(Self.package)")
        _ = await shell("pm grant \(Self.package) android.permission.POST_NOTIFICATIONS")
        // angkat/tolak telepon dari Mac; baca foto = screenshot HP ke clipboard Mac (Android 12 ke bawah: READ_EXTERNAL_STORAGE)
        for permission in ["READ_PHONE_STATE", "ANSWER_PHONE_CALLS", "READ_MEDIA_IMAGES", "READ_EXTERNAL_STORAGE"] {
            _ = await shell("pm grant \(Self.package) android.permission.\(permission)")
        }
        _ = await shell("cmd notification allow_listener \(Self.package)/\(Self.package).NotificationListener")  // Android 12 ke bawah: diabaikan
        // Token = UUID (huruf, angka, '-'), aman di baris perintah shell.
        let started = await shell("am start-foreground-service -n \(Self.package)/.ConnectionService --es token \(token)")
        if started.output.contains("Error") { setup[id] = "belum bisa dijalankan, dicoba lagi"; retryLater(serial) }
    }

    /// Siapkan ulang HP ini 30 detik lagi (bila masih tersambung).
    private func retryLater(_ serial: String) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [weak self] in
            guard let self else { return }
            self.prepared.remove(serial)
            self.phonesChanged(self.devices.phones)
        }
    }

    /// Kirim ke semua aplikasi HP yang tersambung.
    func broadcast(_ message: [String: Any]) { connections.values.filter(\.authed).forEach { $0.send(message) } }

    func isActive(serial: String) -> Bool { hardwareID[serial].map(active.contains) ?? false }
    func isRinging(serial: String) -> Bool { hardwareID[serial].map(ringing.contains) ?? false }

    /// Menu "Bunyikan HP": bunyi keras 30 detik (HP berhenti sendiri dan mengabari), atau hentikan.
    func toggleRing(serial: String) {
        guard let id = hardwareID[serial], let connection = connections.values.first(where: { $0.phoneID == id }) else { return }
        if ringing.contains(id) {
            connection.send(["type": "ring.stop"])
            ringing.remove(id)
            return
        }
        connection.send(["type": "ring.start"])
        ringing.insert(id)
        DispatchQueue.main.asyncAfter(deadline: .now() + 31) { [weak self] in self?.ringing.remove(id) }
    }

    /// Menu "Buka Link di HP": link http(s) dari clipboard Mac → browser HP.
    func openClipboardLinkOnPhone(serial: String) {
        guard let url = NSPasteboard.general.string(forType: .string).flatMap(singleWebURL) else {
            NSApp.activate(ignoringOtherApps: true)
            let alert = NSAlert()
            alert.messageText = "Tidak ada link di clipboard"
            alert.informativeText = "Salin link (http atau https) di Mac dulu, lalu pilih menu ini lagi."
            alert.runModal()
            return
        }
        Task {
            _ = await devices.adb.run(["-s", serial, "shell",
                "am start -a android.intent.action.VIEW -d \(shellQuote(url.absoluteString))"])
        }
    }

    // MARK: Server

    private func startListener() {
        let params = NWParameters.tcp
        // Hanya dari Mac sendiri (adb meneruskan HP ke sini); tidak terbuka ke jaringan.
        params.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: Self.port)!)
        params.allowLocalEndpointReuse = true
        do {
            let listener = try NWListener(using: params)
            listener.newConnectionHandler = { [weak self] conn in
                MainActor.assumeIsolated { self?.accept(conn) }
            }
            listener.stateUpdateHandler = { [weak self] state in
                guard case .failed(let error) = state else { return }
                log.error("Server pendamping gagal: \(error.localizedDescription, privacy: .public); dicoba lagi")
                DispatchQueue.main.asyncAfter(deadline: .now() + 5) { self?.startListener() }
            }
            listener.start(queue: .main)
            self.listener = listener
        } catch {
            log.error("Server pendamping tidak bisa dibuat: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func accept(_ conn: NWConnection) {
        let connection = Connection(conn)
        let key = ObjectIdentifier(connection)
        connections[key] = connection
        connection.onLine = { [weak self, weak connection] line in
            guard let self, let connection else { return }
            self.received(line, from: connection)
        }
        connection.onEnd = { [weak self] in
            guard let self, let ended = self.connections.removeValue(forKey: key) else { return }
            if let id = ended.phoneID, !self.connections.values.contains(where: { $0.phoneID == id }) {
                self.active.remove(id)
                self.shares.abort(phone: id)
            }
        }
        connection.start()
        // Belum kirim hello yang sah dalam 5 detik → putus.
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak connection] in
            if let connection, !connection.authed { connection.close() }
        }
    }

    private func received(_ line: Data, from connection: Connection) {
        guard connection.authed else {
            guard let id = companionAuth(hello: line, tokens: tokens) else {
                log.warning("Sambungan pendamping ditolak (token salah)")
                connection.close()
                return
            }
            // Satu sambungan per HP: yang lama (mis. jalur USB yang sudah mati) diputus.
            connections.values.filter { $0.phoneID == id }.forEach { $0.close() }
            connection.phoneID = id
            connection.send(["type": "hello.ok", "mac": Host.current().localizedName ?? "Mac"])
            if devices.paused.contains(id) { devices.setPaused(id, false) }  // "Sambungkan" ditekan di HP
            active.insert(id)
            log.info("Aplikasi HP tersambung")
            onPhoneConnected()
            return
        }
        guard let message = try? JSONSerialization.jsonObject(with: line) as? [String: Any] else { return }
        guard let id = connection.phoneID else { return }
        if message["type"] as? String == "mac.set" || message["type"] as? String == "phone.pause"
            || message["type"] as? String == "clipboard.image" {
            onCommand(message)
        } else if message["type"] as? String == "ring.stopped" {
            ringing.remove(id)
        } else if (message["type"] as? String)?.hasPrefix("share.") == true {
            shares.handle(message, from: id)
        } else {
            notifications.handle(message, from: id)
        }
    }
}

/// Satu sambungan TCP dari aplikasi HP, dipecah per baris.
@MainActor
private final class Connection {
    var onLine: (Data) -> Void = { _ in }
    var onEnd: () -> Void = {}
    var phoneID: String?
    var authed: Bool { phoneID != nil }
    private let conn: NWConnection
    private var buffer = Data()
    private var nextID = 0

    init(_ conn: NWConnection) { self.conn = conn }

    func start() {
        conn.stateUpdateHandler = { [weak self] state in
            switch state {
            case .failed, .cancelled: MainActor.assumeIsolated { self?.finish() }
            default: break
            }
        }
        conn.start(queue: .main)
        receive()
    }

    private func receive() {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, error in
            MainActor.assumeIsolated {
                guard let self else { return }
                if let data { self.buffer += data }
                while let newline = self.buffer.firstIndex(of: 0x0A) {
                    let line = self.buffer[self.buffer.startIndex..<newline]
                    self.buffer = self.buffer[(newline + 1)...]
                    self.onLine(Data(line))
                }
                // Sebelum hello sah, baris panjang = bukan aplikasi kita.
                if self.buffer.count > (self.authed ? 8 << 20 : 4096) { self.close(); return }
                if isComplete || error != nil { self.close() } else { self.receive() }
            }
        }
    }

    func send(_ message: [String: Any]) {
        nextID += 1
        var message = message
        message["id"] = nextID
        guard var data = try? JSONSerialization.data(withJSONObject: message) else { return }
        data.append(0x0A)
        conn.send(content: data, completion: .contentProcessed { _ in })
    }

    func close() {
        conn.cancel()
        finish()
    }

    private var finished = false
    private func finish() {
        guard !finished else { return }
        finished = true
        onEnd()
    }
}
