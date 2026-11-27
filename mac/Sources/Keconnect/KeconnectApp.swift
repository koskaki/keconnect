import SwiftUI
import Combine
import os

let log = Logger(subsystem: "com.keconnect.mac", category: "app")

@main
struct KeconnectApp: App {
    @StateObject private var devices = DeviceManager()
    @StateObject private var mirror = MirrorTest()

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
                Button(mirror.session?.running == true ? "Hentikan tes mirroring" : "Tes koneksi mirroring") {
                    mirror.toggle(adb: devices.adb, serial: phone.serial)
                }
            }
            if let status = mirror.session?.status, !status.isEmpty {
                Text(status)
            }
            Divider()
            Button("Tentang Keconnect") {
                NSApp.activate(ignoringOtherApps: true)
                NSApp.orderFrontStandardAboutPanel()
            }
            Button("Keluar") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        }
    }
}

/// Menyimpan sesi tes mirroring dan meneruskan perubahannya ke menu.
@MainActor
final class MirrorTest: ObservableObject {
    @Published private(set) var session: ScrcpySession?
    private var forward: Any?

    func toggle(adb: ADBService, serial: String) {
        if let session, session.running { session.stop(); return }
        let session = ScrcpySession(adb: adb, serial: serial)
        forward = session.objectWillChange.sink { [weak self] in self?.objectWillChange.send() }
        self.session = session
        Task { await session.start() }
    }
}
