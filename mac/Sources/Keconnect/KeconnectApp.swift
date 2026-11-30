import SwiftUI
import Combine
import os

let log = Logger(subsystem: "com.keconnect.mac", category: "app")

@main
struct KeconnectApp: App {
    @StateObject private var devices: DeviceManager
    @StateObject private var mirror: MirrorController
    @StateObject private var camera: CameraController
    private let remote: PhoneRemote
    @StateObject private var files: FileSender
    @StateObject private var companion: CompanionServer
    @StateObject private var notifications: PhoneNotifications
    @StateObject private var wizard: SetupWizard
    @AppStorage(DeviceManager.batteryInIconKey) private var batteryInIcon = true

    init() {
        log.info("Keconnect dimulai")
        let devices = DeviceManager()
        _devices = StateObject(wrappedValue: devices)
        let files = FileSender(devices: devices)
        _files = StateObject(wrappedValue: files)
        let notifications = PhoneNotifications()
        _notifications = StateObject(wrappedValue: notifications)
        let companion = CompanionServer(devices: devices, notifications: notifications)
        _companion = StateObject(wrappedValue: companion)
        _wizard = StateObject(wrappedValue: SetupWizard(devices: devices, companion: companion))
        let mirror = MirrorController(devices: devices, files: files)
        _mirror = StateObject(wrappedValue: mirror)
        let camera = CameraController()
        _camera = StateObject(wrappedValue: camera)
        remote = PhoneRemote(devices: devices, mirror: mirror, camera: camera, companion: companion)
    }

    var body: some Scene {
        MenuBarExtra {
            MenuContent(devices: devices, mirror: mirror, camera: camera, files: files, companion: companion, wizard: wizard)
        } label: {
            // Ikon status: Wi-Fi, USB, atau tidak ada HP. Baterai opsional di sampingnya.
            let phone = devices.phones.first { $0.state == "device" }
            Image(systemName: phone == nil ? "iphone.slash" : phone!.isWireless ? "iphone.radiowaves.left.and.right" : "cable.connector")
            if batteryInIcon, let battery = devices.battery {
                Text("\(battery.level)%")
                if battery.charging { Image(systemName: "bolt.fill") }
            }
        }
        Settings { SettingsView(devices: devices, mirror: mirror, camera: camera, notifications: notifications) }
    }
}

/// Isi menu bar.
struct MenuContent: View {
    @ObservedObject var devices: DeviceManager
    @ObservedObject var mirror: MirrorController
    @ObservedObject var camera: CameraController
    @ObservedObject var files: FileSender
    @ObservedObject var companion: CompanionServer
    let wizard: SetupWizard

    // Menu dibuat pendek: status + aksi utama. Sakelar dan daftar pintasan ada di Pengaturan.
    var body: some View {
        let phone = devices.phones.first { $0.state == "device" }
        if let phone {
            if devices.readyCount > 1 { Text("\(devices.readyCount) HP terdeteksi · memakai \(phone.name ?? "HP utama")") }
            Text(phone.statusText + (devices.battery.map { " · \($0.level)%\($0.charging ? " (diisi)" : "")" } ?? ""))
            if !companion.isActive(serial: phone.serial) { Text(companion.statusText(serial: phone.serial)) }  // hanya bila belum aktif
        } else {
            Text(devices.phones.first?.statusText ?? devices.wirelessStatus ?? "Tidak ada HP")
        }
        ForEach(Array(devices.paused).sorted(), id: \.self) { id in
            Button("Sambungkan lagi \(devices.name(of: id)) (diputus dari HP)") { devices.setPaused(id, false) }
        }
        if let status = files.status { Text(status) }
        if let status = mirror.session?.status, !status.isEmpty, !status.hasPrefix("Terhubung") { Text(status) }
        Divider()
        if let phone {
            Button(mirror.isOpen ? "Tutup Layar HP" : "Tampilkan Layar HP") {
                mirror.toggle(adb: devices.adb, serial: phone.serial, title: phone.name ?? "HP")
            }
            Toggle("Pakai Kamera HP", isOn: Binding(get: { camera.isOpen },
                                                    set: { _ in camera.toggle(adb: devices.adb, serial: phone.serial) }))
            Button("Kirim File ke HP…") { files.choose() }
            Button("Buka Link di HP") { companion.openClipboardLinkOnPhone(serial: phone.serial) }
            if companion.isActive(serial: phone.serial) {
                Button(companion.isRinging(serial: phone.serial) ? "Hentikan Bunyi HP" : "Bunyikan HP") {
                    companion.toggleRing(serial: phone.serial)
                }
            }
            Divider()
        }
        Button("Panduan Setup…") { wizard.show() }
        Button("Kirim Laporan Masalah…") { ProblemReport.save(devices: devices) }
        if #available(macOS 14, *) {
            SettingsButton()
        } else {
            // macOS 13 belum punya openSettings; aksi lama ini masih jalan di sana.
            Button("Pengaturan…") {
                NSApp.activate(ignoringOtherApps: true)
                NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
            }
            .keyboardShortcut(",")
        }
        Button("Keluar") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }
}

/// Satu sesi mirroring + jendelanya. Menutup jendela menghentikan sesi, sesi berhenti menutup jendela.
/// Saat jendela tertutup dan HP tersambung, sesi latar (tanpa layar) menjaga clipboard bersama tetap jalan.
@MainActor
final class MirrorController: ObservableObject {
    @Published private(set) var session: ScrcpySession?
    private var window: MirrorWindow?
    private var forward: Any?
    private let devices: DeviceManager
    private let files: FileSender
    let clipboard = ClipboardSync()
    private var background: ScrcpySession?
    private var phonesWatch: Any?
    /// Sambungan putus saat jendela terbuka: jendela dibiarkan, sesi dicoba lagi (USB ↔ Wi-Fi) sampai batas waktu ini.
    private var reconnectDeadline: Date?
    private var lostSerial: String?

    static let audioKey = "phoneAudio"
    var isOpen: Bool { session?.running == true || reconnectDeadline != nil }

    init(devices: DeviceManager, files: FileSender) {
        self.devices = devices
        self.files = files
        clipboard.send = { [weak self] data in (self?.session?.running == true ? self?.session : self?.background)?.send(data) }
        // $phones memberi nilai baru sebelum properti berubah → tunda satu putaran.
        phonesWatch = devices.$phones.sink { [weak self] _ in
            DispatchQueue.main.async { self?.resumeMirror(); self?.autoOpen(); self?.updateBackground() }
        }
    }

    /// Nyalakan/matikan sesi latar sesuai keadaan: HP tersambung, jendela tertutup, clipboard bersama aktif.
    func updateBackground() {
        let phone = devices.phones.first { $0.state == "device" }
        let enabled = UserDefaults.standard.object(forKey: ClipboardSync.key) as? Bool ?? true
        guard let phone, enabled, session?.running != true, reconnectDeadline == nil else {
            stopBackground()
            return
        }
        // Cukup cek ada/tidaknya: `running` baru true setelah Task start() berjalan, jadi tidak bisa dipakai di sini.
        if let background, background.serial == phone.serial { return }
        stopBackground()
        let bg = ScrcpySession(adb: devices.adb, serial: phone.serial, audio: false, video: false)
        bg.onClipboard = { [weak self] in self?.clipboard.received($0) }
        // Berhenti sendiri (HP dicabut, server error) → coba lagi sebentar lagi bila keadaan masih cocok.
        bg.onStop = { [weak self, weak bg] in
            if self?.background === bg { self?.background = nil }
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { self?.updateBackground() }
        }
        background = bg
        log.info("Sesi latar clipboard dimulai")
        bg.start()
    }

    private func stopBackground() {
        background?.onStop = nil
        background?.stop()
        background = nil
    }

    /// Untuk tes: `open -a Keconnect --args --mirror` membuka layar HP begitu HP siap (sekali).
    private var autoOpenPending = CommandLine.arguments.contains("--mirror")
    private func autoOpen() {
        guard autoOpenPending, let phone = devices.phones.first(where: { $0.state == "device" }) else { return }
        autoOpenPending = false
        toggle(adb: devices.adb, serial: phone.serial, title: phone.name ?? "HP")
    }

    /// Dipanggil saat daftar HP berubah atau timer: lanjutkan mirror di jalur yang tersedia, atau menyerah setelah batas waktu.
    private func resumeMirror() {
        guard let deadline = reconnectDeadline, let window, session?.running != true else { return }
        guard Date() < deadline else {
            reconnectDeadline = nil
            window.close()
            updateBackground()
            return
        }
        // Serial lama yang masih tercantum biasanya sisa sebelum adb sadar kabel dicabut → tunggu, kecuali sudah 3 dtk.
        guard let phone = devices.phones.first(where: { $0.state == "device" }),
              phone.serial != lostSerial || Date() > deadline - 27 else { return }
        log.info("Mirror menyambung ulang lewat \(phone.isWireless ? "Wi-Fi" : "USB", privacy: .public)")
        start(adb: devices.adb, serial: phone.serial, in: window)
    }

    func toggle(adb: ADBService, serial: String, title: String) {
        if let session, session.running { session.stop(); return }
        if reconnectDeadline != nil { reconnectDeadline = nil; window?.close(); return }  // "Tutup" saat menunggu
        stopBackground()  // satu server scrcpy saja: sesi mirror juga membawa clipboard
        let window = MirrorWindow(title: title)
        window.onClose = { [weak self] in
            self?.reconnectDeadline = nil
            self?.session?.stop()
            self?.updateBackground()
        }
        window.input.send = { [weak self] data in self?.session?.send(data) }
        window.input.onDropFiles = { [weak self] in self?.files.send($0) }
        self.window = window
        start(adb: adb, serial: serial, in: window)
    }

    /// Toggle suara diubah saat mirror terbuka: jalankan ulang sesi di jendela yang sama
    /// (sesi tanpa suara mengembalikan suara ke speaker HP).
    func restart() {
        guard let old = session, old.running, let window else { return }
        old.onStop = nil
        old.stop()
        start(adb: old.adb, serial: old.serial, in: window)
    }

    private func start(adb: ADBService, serial: String, in window: MirrorWindow) {
        // Jangan biarkan sesi lama tetap hidup di HP tanpa pemilik.
        session?.onStop = nil
        session?.stop()
        let audio = UserDefaults.standard.object(forKey: Self.audioKey) as? Bool ?? true
        let session = ScrcpySession(adb: adb, serial: serial, audio: audio)
        window.show(session.renderer.layer)
        session.onClipboard = { [weak self] in self?.clipboard.received($0) }
        session.onStop = { [weak self, weak window, weak session] in
            guard let self else { return }
            let waiting = self.reconnectDeadline.map { Date() < $0 } ?? false
            if session?.lostConnection == true || waiting {
                // Kabel dicabut / Wi-Fi putus: tunggu HP muncul lagi (lewat jalur lain) tanpa menutup jendela.
                if self.reconnectDeadline == nil { self.reconnectDeadline = Date() + 30 }
                self.lostSerial = serial
                window?.setStatus("Menyambung ulang…")
                for delay in [3.0, 31.0] {  // coba lagi walau daftar HP tidak berubah; terakhir: batas waktu
                    DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in self?.resumeMirror() }
                }
                return
            }
            self.reconnectDeadline = nil
            window?.close()
            self.updateBackground()
        }
        session.onVideoSize = { [weak self, weak window] w, h in
            self?.reconnectDeadline = nil  // gambar sudah masuk: sambung ulang berhasil
            window?.setStatus("")
            window?.fit(width: w, height: h)
        }
        forward = session.objectWillChange.sink { [weak self] in self?.objectWillChange.send() }
        self.session = session
        session.start()
    }
}

/// Tombol Pengaturan untuk macOS 14+. View tersendiri agar `openSettings` (hanya tersedia di View) bisa dipakai.
@available(macOS 14, *)
struct SettingsButton: View {
    @Environment(\.openSettings) private var openSettings
    var body: some View {
        Button("Pengaturan…") {
            NSApp.activate(ignoringOtherApps: true)  // aplikasi menu bar: jendela harus dibawa ke depan
            openSettings()
        }
        .keyboardShortcut(",")
    }
}
