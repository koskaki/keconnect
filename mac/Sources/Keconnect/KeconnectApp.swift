import SwiftUI
import os

let log = Logger(subsystem: "com.keconnect.mac", category: "app")

@main
struct KeconnectApp: App {
    init() { log.info("Keconnect dimulai") }

    var body: some Scene {
        MenuBarExtra("Keconnect", systemImage: "smartphone") {
            Text("Keconnect — belum ada HP")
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
