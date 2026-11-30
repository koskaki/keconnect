import SwiftUI
import AppKit
import KeconnectCore
import CoreImage.CIFilterBuiltins

/// Panduan setup: tiap langkah dicek otomatis lewat adb setiap 2 detik selama jendela terbuka.
/// Muncul sendiri saat Keconnect pertama kali dijalankan; bisa dibuka lagi dari menu.
@MainActor
final class SetupWizard: ObservableObject {
    static let doneKey = "setupDone"
    static let autostartKey = "setupAutostart"
    static let pairedKey = "wirelessPaired"

    @Published private(set) var found = false
    @Published private(set) var authorized = false
    @Published private(set) var security = false
    @Published private(set) var companionReady = false
    @Published private(set) var notificationAccess = false
    @Published private(set) var sdk = 0
    @Published private(set) var isXiaomi = false
    @Published var autostart = UserDefaults.standard.bool(forKey: autostartKey) {
        didSet { UserDefaults.standard.set(autostart, forKey: Self.autostartKey) }
    }
    @Published private(set) var paired = UserDefaults.standard.bool(forKey: pairedKey)
    @Published private(set) var pairStatus: String?
    @Published private(set) var pairing = false
    @Published var code = ""
    /// "IP & port" dari layar kode penyandingan di HP. Dipakai langsung, tanpa mDNS (diblokir di banyak Wi-Fi kantor).
    @Published var pairAddress = ""
    /// QR penyandingan (format Android Studio): HP memindai lalu mengumumkan layanan penyandingan bernama `qrName`.
    private let qrName = "keconnect-" + String(UUID().uuidString.prefix(6))
    private let qrPassword = String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(12))
    lazy var qrImage: NSImage? = {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data("WIFI:T:ADB;S:\(qrName);P:\(qrPassword);;".utf8)
        guard let image = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)) else { return nil }
        let rep = NSCIImageRep(ciImage: image)
        let result = NSImage(size: rep.size)
        result.addRepresentation(rep)
        return result
    }()  // di sini, bukan @State: macro SwiftUI tidak ada di Command Line Tools

    let devices: DeviceManager
    let companion: CompanionServer
    private var window: NSWindow?
    private var timer: Timer?
    private var closeWatch: Any?

    init(devices: DeviceManager, companion: CompanionServer) {
        self.devices = devices
        self.companion = companion
        if !UserDefaults.standard.bool(forKey: Self.doneKey) {
            DispatchQueue.main.async { self.show() }
        }
    }

    private var serial: String? { devices.phones.first { $0.state == "device" }?.serial }
    var wirelessOK: Bool { paired || devices.phones.contains { $0.serial.contains("._adb-tls-") } }
    var allDone: Bool {
        authorized && security && companionReady && notificationAccess && (autostart || !isXiaomi) && (wirelessOK || sdk < 30)
    }

    func show() {
        if window == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 680),
                                  styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
            window.title = "Panduan Setup Keconnect"
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: SetupView(wizard: self))
            window.center()
            closeWatch = NotificationCenter.default.addObserver(
                forName: NSWindow.willCloseNotification, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.timer?.invalidate()
                    self?.timer = nil
                    UserDefaults.standard.set(true, forKey: Self.doneKey)  // ditutup = tidak muncul sendiri lagi
                }
            }
            self.window = window
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        guard timer == nil else { return }
        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { _ = Task { await self?.check() } }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        Task { await check() }
    }

    func close() { window?.close() }

    private var checking = false
    private func check() async {
        guard !checking else { return }
        checking = true
        defer { checking = false }
        found = !devices.phones.isEmpty
        authorized = serial != nil
        paired = UserDefaults.standard.bool(forKey: Self.pairedKey)
        // QR sudah dipindai HP → layanan penyandingan dengan nama kita muncul di Wi-Fi.
        if !paired, !pairing, let address = mdnsAddress(fromServices: await devices.adb.run(["mdns", "services"]).output,
                                                        type: "_adb-tls-pairing._tcp", name: qrName) {
            pairing = true
            pairStatus = "QR terpindai, menyandingkan…"
            await pair(address: address, password: qrPassword)
            pairing = false
        }
        guard let serial else { security = false; companionReady = false; notificationAccess = false; return }
        companionReady = companion.isActive(serial: serial)
        let out = await devices.adb.run(["-s", serial, "shell",
            "getprop ro.product.manufacturer; getprop ro.build.version.sdk; settings get secure enabled_notification_listeners; " +
            "input keyevent 0 2>&1 && echo KC_INPUT_OK"]).output
        let lines = out.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
        guard lines.count >= 3 else { return }
        isXiaomi = ["xiaomi", "redmi", "poco"].contains(lines[0].lowercased())
        sdk = Int(lines[1]) ?? 0
        notificationAccess = lines[2].contains(CompanionServer.package)
        // Xiaomi tanpa "USB debugging (Setelan keamanan)": input ditolak (SecurityException INJECT_EVENTS).
        security = out.contains("KC_INPUT_OK") && !out.contains("Exception")
    }

    // MARK: aksi di HP

    private func shell(_ command: String) {
        guard let serial else { return }
        Task { _ = await devices.adb.run(["-s", serial, "shell", command]) }
    }

    func openCompanion() { shell("am start -n \(CompanionServer.package)/.MainActivity") }
    func openNotificationAccess() { shell("am start -a android.settings.ACTION_NOTIFICATION_LISTENER_SETTINGS") }
    func openDeveloperOptions() { shell("am start -a android.settings.APPLICATION_DEVELOPMENT_SETTINGS") }
    func openAutostart() {
        shell("am start -n com.miui.securitycenter/com.miui.permcenter.autostart.AutoStartManagementActivity")
    }
    /// HP mungkin bertanya "Izinkan wireless debugging di jaringan ini?" → Selalu izinkan.
    func enableWirelessDebugging() {
        shell("settings put global adb_wifi_enabled 1; am start -a android.settings.APPLICATION_DEVELOPMENT_SETTINGS")
    }

    /// Cari layar "kode penyandingan" yang sedang terbuka di HP (mDNS), lalu `adb pair` dengan kode 6 angka.
    func pair(code: String) {
        let code = code.filter(\.isNumber)
        guard code.count == 6 else { pairStatus = "Kodenya harus 6 angka."; return }
        pairing = true
        pairStatus = "Mencari HP di Wi-Fi…"
        let typed = pairAddress.trimmingCharacters(in: .whitespaces)
        Task {
            defer { pairing = false }
            var address: String? = typed.split(separator: ":").count == 2 && Int(typed.split(separator: ":")[1]) != nil ? typed : nil
            for _ in 0..<8 where address == nil {
                address = mdnsAddress(fromServices: await devices.adb.run(["mdns", "services"]).output, type: "_adb-tls-pairing._tcp")
                if address == nil { try? await Task.sleep(nanoseconds: 1_000_000_000) }
            }
            guard let address else {
                pairStatus = "HP tidak ditemukan otomatis (Wi-Fi ini memblokir pencarian). Ketik alamat IP & port yang tertera di layar kode HP."
                return
            }
            await pair(address: address, password: code)
        }
    }

    private func pair(address: String, password: String) async {
        let result = await devices.adb.run(["pair", address, password])
        if result.output.contains("Successfully paired") {
            UserDefaults.standard.set(true, forKey: Self.pairedKey)
            paired = true
            pairStatus = "Berhasil. Setelah HP restart, Keconnect tersambung lagi lewat Wi-Fi tanpa kabel."
        } else {
            log.info("adb pair gagal: \(result.output, privacy: .public)")
            pairStatus = "Belum berhasil. Pindai QR atau ketik kodenya lagi (kode berganti tiap layar dibuka)."
        }
    }
}

struct SetupView: View {
    @ObservedObject var wizard: SetupWizard

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Siapkan HP sekali saja. Centang hijau muncul sendiri begitu langkahnya beres.")
                    .foregroundStyle(.secondary)
                Step(icon: "hand.tap", title: "1. Nyalakan Opsi pengembang", done: wizard.found || wizard.authorized,
                     text: "Di HP: Setelan → Tentang ponsel → ketuk \"Versi OS\" (atau \"Nomor build\") 7 kali sampai muncul tulisan Anda sekarang developer.")
                Step(icon: "cable.connector", title: "2. Nyalakan USB debugging lalu colok kabel", done: wizard.found || wizard.authorized,
                     text: "Setelan → Setelan tambahan → Opsi pengembang → nyalakan USB debugging. Lalu colok HP ke Mac pakai kabel data.")
                Step(icon: "checkmark.shield", title: "3. Izinkan Mac ini", done: wizard.authorized,
                     text: "Di layar HP muncul \"Izinkan USB debugging?\". Centang \"Selalu izinkan dari komputer ini\", lalu ketuk Izinkan.")
                Step(icon: "lock.open", title: "4. Izinkan kontrol dari Mac", done: wizard.security,
                     text: "Khusus Xiaomi/POCO: di Opsi pengembang, nyalakan \"USB debugging (Setelan keamanan)\". Butuh kartu SIM dan akun Xiaomi. HP lain biasanya langsung centang.") {
                    Button("Buka Opsi pengembang di HP") { wizard.openDeveloperOptions() }.disabled(!wizard.authorized)
                }
                Step(icon: "bell.badge", title: "5. Aplikasi Keconnect di HP & akses notifikasi",
                     done: wizard.companionReady && wizard.notificationAccess,
                     text: "Aplikasi Keconnect dipasang otomatis ke HP. Pastikan \"Akses notifikasi\" untuk Keconnect menyala agar notifikasi HP muncul di Mac.") {
                    HStack {
                        Button("Buka Keconnect di HP") { wizard.openCompanion() }
                        Button("Buka Akses notifikasi") { wizard.openNotificationAccess() }
                    }
                    .disabled(!wizard.authorized)
                }
                if wizard.isXiaomi {
                    Step(icon: "arrow.clockwise.circle", title: "6. Nyalakan Autostart", done: wizard.autostart,
                         text: "Agar Keconnect di HP tetap jalan setelah HP restart. Cari Keconnect di daftar, nyalakan sakelarnya. Status ini tidak bisa dibaca Mac, jadi centang sendiri bila sudah.") {
                        Button("Buka Autostart di HP") { wizard.openAutostart() }.disabled(!wizard.authorized)
                        Toggle("Sudah saya nyalakan", isOn: $wizard.autostart)
                    }
                }
                if wizard.sdk == 0 || wizard.sdk >= 30 {
                    Step(icon: "wifi", title: "\(wizard.isXiaomi ? 7 : 6). Wi-Fi tanpa kabel setelah HP restart", done: wizard.wirelessOK,
                         text: "HP dan Mac harus di Wi-Fi yang sama. Ketuk tombol di bawah (bila HP bertanya, pilih Selalu izinkan di jaringan ini). Lalu di HP: Opsi pengembang → Wireless debugging → \"Sambungkan perangkat dengan kode QR\", dan pindai kode ini.") {
                        Button("Nyalakan Wireless debugging di HP") { wizard.enableWirelessDebugging() }.disabled(!wizard.authorized)
                        if !wizard.wirelessOK, let qr = wizard.qrImage {
                            Image(nsImage: qr).interpolation(.none).resizable().frame(width: 180, height: 180)
                                .padding(8).background(Color.white).cornerRadius(8)
                                .accessibilityLabel("Kode QR penyandingan Wi-Fi")
                        }
                        Text("QR tidak bereaksi? Wi-Fi kantor sering memblokirnya. Pilih \"Sambungkan perangkat dengan kode penyandingan\", lalu ketik alamat IP & port serta 6 angka yang tertera:")
                            .font(.callout).foregroundStyle(.secondary)
                        HStack {
                            TextField("IP & port, mis. 10.31.49.213:37123", text: $wizard.pairAddress).frame(width: 250)
                            TextField("Kode 6 angka", text: $wizard.code).frame(width: 110)
                                .onSubmit { wizard.pair(code: wizard.code) }
                            Button("Sandingkan") { wizard.pair(code: wizard.code) }.disabled(wizard.pairing)
                        }
                        if let status = wizard.pairStatus { Text(status).font(.callout).foregroundStyle(.secondary) }
                    }
                }
                HStack {
                    Text(wizard.allDone ? "Semua siap. Keconnect bisa dipakai sepenuhnya." : "Jendela ini boleh ditutup. Buka lagi dari menu Keconnect → Panduan Setup.")
                        .foregroundStyle(wizard.allDone ? .green : .secondary)
                    Spacer()
                    Button(wizard.allDone ? "Selesai" : "Tutup") { wizard.close() }.keyboardShortcut(.defaultAction)
                }
                .padding(.top, 6)
            }
            .padding(24)
        }
        .frame(minWidth: 520, minHeight: 480)
    }
}

/// Satu langkah: gambar, judul, penjelasan, tombol aksi, dan centang hijau bila sudah beres.
private struct Step<Actions: View>: View {
    let icon: String
    let title: String
    let done: Bool
    let text: String
    @ViewBuilder var actions: Actions

    init(icon: String, title: String, done: Bool, text: String, @ViewBuilder actions: () -> Actions = { EmptyView() }) {
        self.icon = icon
        self.title = title
        self.done = done
        self.text = text
        self.actions = actions()
    }

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 26))
                .frame(width: 44, height: 44)
                .foregroundStyle(done ? .green : .accentColor)
                .background(RoundedRectangle(cornerRadius: 10).fill(.quaternary))
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(title).font(.headline)
                    Spacer()
                    Image(systemName: done ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(done ? .green : .secondary)
                        .font(.title2)
                        .accessibilityLabel(done ? "Selesai" : "Belum")
                }
                Text(text).fixedSize(horizontal: false, vertical: true).foregroundStyle(.secondary)
                actions
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(.quaternary.opacity(0.5)))
    }
}
