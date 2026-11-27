import SwiftUI
import os

let log = Logger(subsystem: "com.keconnect.mac", category: "app")

@main
struct KeconnectApp: App {
    @StateObject private var devices = DeviceManager()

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
            Button("Tentang Keconnect") {
                NSApp.activate(ignoringOtherApps: true)
                NSApp.orderFrontStandardAboutPanel()
            }
            Button("Keluar") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        }
    }
}
