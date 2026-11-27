import SwiftUI
import Combine
import os

let log = Logger(subsystem: "com.keconnect.mac", category: "app")

@main
struct KeconnectApp: App {
    @StateObject private var devices = DeviceManager()
    @StateObject private var mirror = MirrorController()
    @AppStorage(MirrorController.audioKey) private var audio = true

    init() { log.info("Keconnect dimulai") }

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
@MainActor
final class MirrorController: ObservableObject {
    @Published private(set) var session: ScrcpySession?
    private var window: MirrorWindow?
    private var forward: Any?

    static let audioKey = "phoneAudio"

    func toggle(adb: ADBService, serial: String, title: String) {
        if let session, session.running { session.stop(); return }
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
        session.onStop = { [weak window] in window?.close() }
        session.onVideoSize = { [weak window] w, h in window?.fit(width: w, height: h) }
        forward = session.objectWillChange.sink { [weak self] in self?.objectWillChange.send() }
        self.session = session
        Task { await session.start() }
    }
}
