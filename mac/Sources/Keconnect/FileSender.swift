import AppKit
import KeconnectCore
import UserNotifications

/// Kirim file/folder Mac → HP lewat `adb push` ke /sdcard/Download/Keconnect/. File .apk bisa langsung diinstal.
/// Sumber: seret ke jendela mirror, seret ke ikon menu bar, atau menu "Kirim File ke HP…".
@MainActor
final class FileSender: NSObject, ObservableObject, NSWindowDelegate, NSDraggingDestination, UNUserNotificationCenterDelegate {
    /// Progres untuk menu, mis. "Mengirim video.mp4… 45%".
    @Published private(set) var status: String?
    private let devices: DeviceManager
    private var queue: [URL] = []
    private var busy = false
    static let folder = "/sdcard/Download/Keconnect/"

    init(devices: DeviceManager) {
        self.devices = devices
        super.init()
        UNUserNotificationCenter.current().delegate = self
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.attachToMenuBarIcon() }
    }

    func choose() {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        panel.prompt = "Kirim ke HP"
        if panel.runModal() == .OK { send(panel.urls) }
    }

    func send(_ urls: [URL]) {
        queue += urls
        guard !busy else { return }  // sedang mengirim: ikut antre
        Task { await drain() }
    }

    private func drain() async {
        busy = true
        defer { busy = false }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        var done: [String] = []
        var failed: [String] = []
        var phoneName = "HP"
        while !queue.isEmpty {
            let url = queue.removeFirst()
            guard let phone = devices.phones.first(where: { $0.state == "device" }) else {
                failed.append("\(url.lastPathComponent): tidak ada HP")
                continue
            }
            phoneName = phone.name ?? "HP"
            let error = url.pathExtension.lowercased() == "apk" && askInstall(url)
                ? await install(url, serial: phone.serial)
                : await push(url, serial: phone.serial)
            if let error { failed.append("\(url.lastPathComponent): \(error)") } else { done.append(url.lastPathComponent) }
        }
        if !done.isEmpty {
            status = "✓ Terkirim ke \(phoneName): \(done.count == 1 ? done[0] : "\(done.count) item")"
            notify("Terkirim ke \(phoneName)", done.joined(separator: ", "))
        }
        if !failed.isEmpty {
            status = "Gagal: \(failed[0])"
            notify("Gagal mengirim ke HP", failed.joined(separator: "\n"))
        }
    }

    /// nil = berhasil.
    private func push(_ url: URL, serial: String) async -> String? {
        let adb = devices.adb
        let name = url.lastPathComponent
        let remote = Self.folder + name
        let total = max(1, Self.size(of: url))
        status = "Mengirim \(name)…"
        _ = await adb.run(["-s", serial, "shell", "mkdir -p \(shellQuote(Self.folder))"])
        // adb tidak menampilkan progres bila bukan terminal → ukur ukuran di HP tiap detik.
        let poll = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                let out = await adb.run(["-s", serial, "shell", "du -sk \(shellQuote(remote))"]).output
                guard !Task.isCancelled, let kb = out.split(whereSeparator: \.isWhitespace).first.flatMap({ Int($0) }) else { continue }
                self?.status = "Mengirim \(name)… \(min(99, kb * 1024 * 100 / total))%"
            }
        }
        let result = await adb.run(["-s", serial, "push", url.path, Self.folder])
        poll.cancel()
        guard result.ok else {
            log.error("adb push gagal: \(result.output, privacy: .public)")
            return result.output.split(separator: "\n").last.map(String.init) ?? "gagal"
        }
        // Android 11+ mencatat file baru ke Galeri sendiri; siaran ini untuk Android lama.
        // shortcut: siaran ini tidak memindai isi folder di Android lama; pakai `find` + siaran per file bila perlu.
        let uri = URL(fileURLWithPath: remote).absoluteString
        _ = await adb.run(["-s", serial, "shell", "am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d \(shellQuote(uri))"])
        return nil
    }

    private func askInstall(_ url: URL) -> Bool {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Instal \(url.lastPathComponent) di HP?"
        alert.informativeText = "Bila HP bertanya, ketuk Izinkan/Instal."
        alert.addButton(withTitle: "Instal")
        alert.addButton(withTitle: "Kirim sebagai file")
        return alert.runModal() == .alertFirstButtonReturn
    }

    private func install(_ url: URL, serial: String) async -> String? {
        status = "Menginstal \(url.lastPathComponent)… (cek layar HP)"
        let result = await devices.adb.run(["-s", serial, "install", "-r", url.path])
        if let error = installError(result.output) {
            log.error("adb install gagal: \(result.output, privacy: .public)")
            return error
        }
        return nil
    }

    private static func size(of url: URL) -> Int {
        let files = (FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey])?.allObjects as? [URL]) ?? []
        return (files.isEmpty ? [url] : files).reduce(0) { $0 + ((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
    }

    private func notify(_ title: String, _ body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }

    // Keconnect sering "aktif" (menu terbuka): tetap tampilkan notifikasinya.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    // MARK: Seret ke ikon menu bar

    /// Ikon MenuBarExtra tidak punya API drop. NSWindow meneruskan pesan seret ke delegate-nya,
    /// jadi daftarkan jendela ikon itu dan jadikan objek ini delegate-nya.
    private func attachToMenuBarIcon(tries: Int = 10) {
        guard let window = NSApp.windows.first(where: { $0.className.contains("StatusBarWindow") }) else {
            if tries > 0 { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.attachToMenuBarIcon(tries: tries - 1) } }
            return
        }
        guard window.delegate == nil else { log.warning("Jendela ikon menu bar sudah punya delegate; drop ke ikon nonaktif"); return }
        window.registerForDraggedTypes([.fileURL])
        window.delegate = self
    }

    func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { sender.fileURLs.isEmpty ? [] : .copy }

    func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let urls = sender.fileURLs
        send(urls)
        return !urls.isEmpty
    }
}

extension NSDraggingInfo {
    var fileURLs: [URL] {
        draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
    }
}
