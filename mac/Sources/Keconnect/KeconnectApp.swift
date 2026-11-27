import SwiftUI
import Combine
import os

let log = Logger(subsystem: "com.keconnect.mac", category: "app")

@main
struct KeconnectApp: App {
    @StateObject private var devices: DeviceManager
    @StateObject private var mirror: MirrorController
    @AppStorage(MirrorController.audioKey) private var audio = true
    @AppStorage(ClipboardSync.key) private var clipboard = true

    init() {
        log.info("Keconnect dimulai")
        let devices = DeviceManager()
        _devices = StateObject(wrappedValue: devices)
        _mirror = StateObject(wrappedValue: MirrorController(devices: devices))
    }

    var body: some Scene {
        MenuBarExtra("Keconnect", systemImage: "smartphone") {
            if devices.phones.isEmpty {
                Text("Tidak ada HP")
            }
            ForEach(devices.phones) { phone in
                Text(phone.statusText)
                if let version = phone.androidVersion {
                    Text("Android \(version)")
                }
            }
            Divider()
            if let phone = devices.phones.first(where: { $0.state == "device" }) {
                Button(mirror.session?.running == true ? "Tutup Layar HP" : "Tampilkan Layar HP") {
                    mirror.toggle(adb: devices.adb, serial: phone.serial, title: phone.name ?? "HP")
                }
            }
            Toggle("Suara HP di Mac", isOn: $audio)
                .onChange(of: audio) { mirror.restart() }
            Toggle("Clipboard bersama", isOn: $clipboard)
                .onChange(of: clipboard) { mirror.updateBackground() }
            if let status = mirror.session?.status, !status.isEmpty {
                Text(status)
            }
            Divider()
            Menu("Pintasan keyboard") {
                ForEach(InputView.shortcuts, id: \.key) { s in
                    Text("⌘\(s.key.uppercased())  \(s.label)")
                }
                Text("Klik kanan  Kembali (Back)")
                Text("Klik tengah  Beranda (Home)")
            }
            Button("Tentang Keconnect") {
                NSApp.activate(ignoringOtherApps: true)
                NSApp.orderFrontStandardAboutPanel()
            }
            Button("Keluar") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        }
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
    private let clipboard = ClipboardSync()
    private var background: ScrcpySession?
    private var phonesWatch: Any?

    static let audioKey = "phoneAudio"

    init(devices: DeviceManager) {
        self.devices = devices
        clipboard.send = { [weak self] data in (self?.session?.running == true ? self?.session : self?.background)?.send(data) }
        // $phones memberi nilai baru sebelum properti berubah → tunda satu putaran.
        phonesWatch = devices.$phones.sink { [weak self] _ in DispatchQueue.main.async { self?.updateBackground() } }
    }

    /// Nyalakan/matikan sesi latar sesuai keadaan: HP tersambung, jendela tertutup, clipboard bersama aktif.
    func updateBackground() {
        let phone = devices.phones.first { $0.state == "device" }
        let enabled = UserDefaults.standard.object(forKey: ClipboardSync.key) as? Bool ?? true
        guard let phone, enabled, session?.running != true else {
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
        Task { await bg.start() }
    }

    private func stopBackground() {
        background?.onStop = nil
        background?.stop()
        background = nil
    }

    func toggle(adb: ADBService, serial: String, title: String) {
        if let session, session.running { session.stop(); return }
        stopBackground()  // satu server scrcpy saja: sesi mirror juga membawa clipboard
        let window = MirrorWindow(title: title)
        window.onClose = { [weak self] in self?.session?.stop() }
        window.input.send = { [weak self] data in self?.session?.send(data) }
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
        let audio = UserDefaults.standard.object(forKey: Self.audioKey) as? Bool ?? true
        let session = ScrcpySession(adb: adb, serial: serial, audio: audio)
        window.show(session.renderer.layer)
        session.onClipboard = { [weak self] in self?.clipboard.received($0) }
        session.onStop = { [weak self, weak window] in
            window?.close()
            self?.updateBackground()
        }
        session.onVideoSize = { [weak window] w, h in window?.fit(width: w, height: h) }
        forward = session.objectWillChange.sink { [weak self] in self?.objectWillChange.send() }
        self.session = session
        Task { await session.start() }
    }
}
