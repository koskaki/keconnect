import AppKit

/// Menu "Kirim Laporan Masalah…": simpan info perangkat + log Keconnect 3 jam terakhir ke Desktop.
/// Isi notifikasi dan clipboard tidak pernah ditulis ke log (privasi bawaan os.Logger), jadi tidak ikut.
enum ProblemReport {
    @MainActor
    static func save(devices: DeviceManager) {
        let adb = devices.adb
        let serial = devices.phones.first { $0.state == "device" }?.serial
        Task {
            var text = "Laporan Keconnect \(Date())\n"
            text += "Keconnect \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"), "
            text += "macOS \(ProcessInfo.processInfo.operatingSystemVersionString)\n\n"
            text += "== adb devices ==\n" + (await adb.run(["devices", "-l"])).output
            if let serial {
                text += "\n== HP ==\n" + (await adb.run(["-s", serial, "shell",
                    "getprop ro.product.model; getprop ro.build.version.release; getprop ro.mi.os.version.name; " +
                    "dumpsys package \(CompanionServer.package) | grep versionCode"])).output
            }
            text += "\n== Log ==\n" + run("/usr/bin/log", ["show", "--style", "compact", "--info", "--last", "3h",
                                                         "--predicate", "subsystem == \"com.keconnect.mac\""])
            let stamp = Date().formatted(.iso8601.year().month().day().time(includingFractionalSeconds: false))
                .replacingOccurrences(of: ":", with: ".")
            let url = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("Keconnect-laporan-\(stamp).txt")
            do {
                try text.write(to: url, atomically: true, encoding: .utf8)
                NSWorkspace.shared.activateFileViewerSelecting([url])
            } catch {
                let alert = NSAlert()
                alert.messageText = "Laporan tidak bisa disimpan ke Desktop"
                alert.informativeText = error.localizedDescription
                alert.runModal()
            }
        }
    }

    private static func run(_ path: String, _ args: [String]) -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = args
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        guard (try? process.run()) != nil else { return "(gagal membaca log)" }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(decoding: data, as: UTF8.self)
    }
}
