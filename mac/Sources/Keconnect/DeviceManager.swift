import AppKit
import Network
import KeconnectCore

struct Phone: Identifiable {
    let serial: String
    let state: String
    let isWireless: Bool
    var name: String?
    var androidVersion: String?
    var id: String { serial }

    var statusText: String {
        let label = name ?? "HP"
        switch state {
        case "device": return "\(label) — Tersambung (\(isWireless ? "Wi-Fi" : "USB"))"
        case "unauthorized": return "HP terdeteksi — Buka HP dan ketuk Izinkan"
        default: return "HP terdeteksi — sedang menyambung…"
        }
    }
}

/// Daftar HP yang tersambung, diperbarui otomatis. Juga mengatur wireless:
/// HP dicolok → simpan IP Wi-Fi + `adb tcpip 5555`; kabel dicabut → `adb connect` otomatis; dicolok lagi → kembali ke USB.
@MainActor
final class DeviceManager: ObservableObject {
    @Published private(set) var phones: [Phone] = []
    /// Keterangan saat belum ada HP tapi sedang mencoba lewat Wi-Fi.
    @Published private(set) var wirelessStatus: String?
    /// Baterai HP yang tersambung, diperbarui tiap 60 detik.
    @Published private(set) var battery: BatteryInfo?
    static let batteryInIconKey = "batteryInIcon"
    private var batteryTimer: Timer?
    let adb = ADBService()
    private var info: [String: (name: String, version: String)] = [:]

    /// Perangkat dikenal: serial USB → IP Wi-Fi terakhir.
    private static let knownKey = "knownPhones"
    private var known: [String: String] {
        get { UserDefaults.standard.dictionary(forKey: Self.knownKey) as? [String: String] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: Self.knownKey) }
    }
    private var preparing: Set<String> = []
    private var reconnectTask: Task<Void, Never>?
    private var wakeWatch: Any?
    private let network = NWPathMonitor()

    init() {
        // adb server harus dinyalakan oleh Keconnect sendiri: izin "Jaringan Lokal" macOS mengikuti siapa yang
        // menyalakannya. Server sisa dari Terminal tidak punya izin itu → `adb connect` gagal "No route to host".
        Task { [adb] in
            _ = await adb.run(["kill-server"])
            adb.trackDevices { [weak self] entries in
                MainActor.assumeIsolated { self?.update(entries) }
            }
        }
        // Mac bangun dari sleep atau jaringan berubah → coba sambung ulang segera (backoff diulang dari awal).
        wakeWatch = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.reconnectNow() }
        }
        network.pathUpdateHandler = { [weak self] path in
            guard path.status == .satisfied else { return }
            DispatchQueue.main.async { self?.reconnectNow() }
        }
        network.start(queue: .main)
        let timer = Timer(timeInterval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshBattery() }
        }
        RunLoop.main.add(timer, forMode: .common)
        batteryTimer = timer
    }

    private func refreshBattery() {
        guard let phone = phones.first(where: { $0.state == "device" }) else { battery = nil; return }
        Task {
            let info = BatteryInfo.parse(await adb.run(["-s", phone.serial, "shell", "dumpsys battery"]).output)
            if info != battery { battery = info }
        }
    }

    private var hasPhone: Bool { phones.contains { $0.state == "device" } }

    private func reconnectNow() {
        reconnectTask?.cancel()
        reconnectTask = nil
        startReconnect()
    }

    /// Tidak ada HP siap → coba `adb connect` ke IP terakhir, jeda 2, 4, 8 … maks 30 detik.
    private func startReconnect() {
        guard reconnectTask == nil, !hasPhone, let (usbSerial, ip) = known.first else { return }
        // shortcut: satu HP saja (IP dikenal pertama); daftar banyak HP menyusul bila dibutuhkan.
        let address = "\(ip):5555"
        reconnectTask = Task { [weak self] in
            defer { if !Task.isCancelled { self?.reconnectTask = nil } }  // task lama yang dibatalkan jangan hapus yang baru
            var delay: UInt64 = 2
            // Jeda dulu: saat `adb tcpip` atau kabel dicolok ulang, HP hilang sebentar lalu muncul lagi lewat USB.
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: delay * 1_000_000_000)
                guard !Task.isCancelled, let self, !self.hasPhone else { break }
                // Entri Wi-Fi lama yang "offline" (mis. setelah sleep) harus diputus dulu agar connect benar-benar mencoba.
                if self.phones.contains(where: { $0.serial == address && $0.state != "device" }) {
                    _ = await self.adb.run(["disconnect", address])
                }
                let result = await self.adb.run(["connect", address])
                if result.output.contains("connected to") {
                    // IP bisa saja sudah dipakai HP orang lain di jaringan yang sama (DHCP) → pastikan ini HP kita.
                    let id = await self.adb.run(["-s", address, "shell", "getprop ro.serialno"])
                    // Hanya putus bila nomor seri terbaca dan jelas berbeda (gagal baca = belum bisa dipastikan, biarkan).
                    if !id.ok || id.output.trimmingCharacters(in: .whitespacesAndNewlines) == usbSerial {
                        self.wirelessStatus = nil
                        break
                    }
                    log.warning("Perangkat di \(address, privacy: .public) bukan HP yang dikenal, diputus")
                    _ = await self.adb.run(["disconnect", address])
                    self.wirelessStatus = "HP tidak ditemukan di Wi-Fi ini — colok kabel sekali"
                    delay = min(delay * 2, 30)
                    continue
                }
                log.info("Sambung Wi-Fi gagal: \(result.output.trimmingCharacters(in: .whitespacesAndNewlines), privacy: .public)")
                self.wirelessStatus = result.output.contains("refused")
                    ? "HP restart — colok kabel sekali untuk mengaktifkan wireless lagi"
                    : "Mencari HP lewat Wi-Fi…"
                delay = min(delay * 2, 30)
            }
        }
    }

    /// HP tersambung lewat USB: simpan IP Wi-Fi, nyalakan adb lewat Wi-Fi (sekali per HP menyala), putus jalur Wi-Fi ganda.
    private func prepareWireless(_ serial: String) async {
        guard !preparing.contains(serial) else { return }
        preparing.insert(serial)
        defer { preparing.remove(serial) }
        guard let ip = wifiAddress(fromIPRoute: await adb.run(["-s", serial, "shell", "ip route"]).output) else { return }
        known[serial] = ip
        let address = "\(ip):5555"
        // USB dan Wi-Fi sekaligus → pakai USB saja.
        if phones.contains(where: { $0.serial == address }) { _ = await adb.run(["disconnect", address]) }
        let port = await adb.run(["-s", serial, "shell", "getprop service.adb.tcp.port"]).output
        guard port.trimmingCharacters(in: .whitespacesAndNewlines) != "5555" else { return }
        // adbd di HP restart → HP hilang sebentar dari daftar USB lalu muncul lagi; sesi yang jalan akan menyambung ulang.
        log.info("Mengaktifkan adb Wi-Fi di \(ip, privacy: .public)")
        _ = await adb.run(["-s", serial, "tcpip", "5555"])
    }

    private func update(_ entries: [DeviceEntry]) {
        let old = Set(phones.map(\.serial))
        phones = entries.map { e in
            Phone(serial: e.serial, state: e.state, isWireless: e.isWireless,
                  name: info[e.serial]?.name, androidVersion: info[e.serial]?.version)
        }
        let new = Set(phones.map(\.serial))
        if old != new { log.info("HP tersambung: \(new.count)") }
        for phone in phones where phone.state == "device" && info[phone.serial] == nil {
            Task { await fetchInfo(phone.serial) }
        }
        for phone in phones where phone.state == "device" && !phone.isWireless {
            Task { await prepareWireless(phone.serial) }
        }
        if hasPhone { wirelessStatus = nil } else { startReconnect() }
        refreshBattery()  // HP baru tersambung/terputus: jangan tunggu 60 detik
    }

    private func fetchInfo(_ serial: String) async {
        let result = await adb.run(["-s", serial, "shell",
            "getprop ro.product.marketname; getprop ro.product.brand; getprop ro.product.model; getprop ro.build.version.release"])
        guard result.ok else { return }
        let lines = result.output.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard lines.count >= 4 else { return }
        let name = lines[0].isEmpty ? "\(lines[1].capitalized) \(lines[2])" : lines[0]
        info[serial] = (name, lines[3])
        if let i = phones.firstIndex(where: { $0.serial == serial }) {
            phones[i].name = name
            phones[i].androidVersion = lines[3]
        }
    }
}
