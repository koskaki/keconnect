import AppKit
import UserNotifications

/// Notifikasi HP (dari aplikasi pendamping) → notifikasi asli macOS. Aplikasi bisa dimatikan satu per satu di Pengaturan.
@MainActor
final class PhoneNotifications: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    private static let appsKey = "phoneApps", blockedKey = "blockedPhoneApps"
    static let soundKey = "phoneNotificationSound", enabledKey = "phoneNotificationsEnabled"
    /// Notifikasi "Diterima dari HP" (ShareReceiver) dengan tombol Tampilkan di Finder.
    static let receivedCategory = "received"
    private static let callCategory = "call"
    /// Nada notifikasi bawaan HP, dikirim HP setiap tersambung. ~/Library/Sounds dibaca macOS untuk UNNotificationSound(named:).
    private static let soundName = "Keconnect-HP.wav"
    private static let soundFile = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Sounds/\(soundName)")

    /// Aplikasi HP (dari daftar HP + yang pernah mengirim notifikasi): paket → nama. Untuk daftar di Pengaturan.
    @Published private(set) var apps: [String: String] = UserDefaults.standard.dictionary(forKey: appsKey) as? [String: String] ?? [:] {
        didSet { UserDefaults.standard.set(apps, forKey: Self.appsKey) }
    }
    @Published private(set) var blocked: Set<String> = Set(UserDefaults.standard.stringArray(forKey: blockedKey) ?? []) {
        didSet { UserDefaults.standard.set(Array(blocked), forKey: Self.blockedKey) }
    }
    private let center = UNUserNotificationCenter.current()
    /// Kirim perintah ke HP tertentu (diisi CompanionServer).
    var send: (_ phoneID: String, _ message: [String: Any]) -> Void = { _, _ in }
    /// Kategori = susunan tombol. macOS butuh kategori didaftarkan sebelum notifikasi dipasang.
    private var categories: [String: UNNotificationCategory] = [:]

    override init() {
        super.init()
        center.delegate = self
        categories[Self.receivedCategory] = UNNotificationCategory(
            identifier: Self.receivedCategory,
            actions: [UNNotificationAction(identifier: "reveal", title: "Tampilkan di Finder", options: [.foreground])],
            intentIdentifiers: [])
        categories[Self.callCategory] = UNNotificationCategory(
            identifier: Self.callCategory,
            actions: [UNNotificationAction(identifier: "answer", title: "Angkat", options: []),
                      UNNotificationAction(identifier: "decline", title: "Tolak", options: [.destructive])],
            intentIdentifiers: [])
        center.setNotificationCategories(Set(categories.values))
        center.requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    func setEnabled(_ enabled: Bool, package: String) {
        if enabled { blocked.remove(package) } else { blocked.insert(package) }
    }

    /// Pesan dari HP yang sudah lolos token.
    func handle(_ message: [String: Any], from phoneID: String) {
        switch message["type"] as? String {
        case "notification.posted": posted(message, from: phoneID)
        case "call.incoming":
            guard let key = message["key"] as? String,
                  UserDefaults.standard.object(forKey: Self.enabledKey) as? Bool ?? true else { return }
            let content = UNMutableNotificationContent()
            let caller = message["caller"] as? String ?? ""
            content.title = caller.isEmpty ? "Panggilan masuk" : "Panggilan dari \(caller)"
            content.body = "Suara telepon tetap di HP atau earphone."
            content.categoryIdentifier = Self.callCategory
            content.userInfo = ["call": true, "phone": phoneID]
            content.sound = .default
            center.add(UNNotificationRequest(identifier: "call:" + key, content: content, trigger: nil))
        case "call.ended":
            if let key = message["key"] as? String { center.removeDeliveredNotifications(withIdentifiers: ["call:" + key]) }
        case "apps":
            for app in message["apps"] as? [[String: Any]] ?? [] {
                if let package = app["package"] as? String, let name = app["app"] as? String, apps[package] != name { apps[package] = name }
            }
        case "sound":
            guard let wav = (message["wav"] as? String).flatMap({ Data(base64Encoded: $0) }), wav.starts(with: Data("RIFF".utf8)) else { return }
            try? FileManager.default.createDirectory(at: Self.soundFile.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? wav.write(to: Self.soundFile)
        case "notification.removed":
            if let key = message["key"] as? String { center.removeDeliveredNotifications(withIdentifiers: [key]) }
        default: break
        }
    }

    private func posted(_ message: [String: Any], from phoneID: String) {
        guard let key = message["key"] as? String, let package = message["package"] as? String else { return }
        let app = message["app"] as? String ?? package
        if apps[package] != app { apps[package] = app }
        guard UserDefaults.standard.object(forKey: Self.enabledKey) as? Bool ?? true, !blocked.contains(package) else { return }

        let content = UNMutableNotificationContent()
        let title = message["title"] as? String ?? ""
        content.title = title.isEmpty ? app : title
        if !title.isEmpty { content.subtitle = app }
        content.body = message["text"] as? String ?? ""
        content.threadIdentifier = package  // dikelompokkan per aplikasi di Pusat Notifikasi
        content.userInfo = ["key": key, "phone": phoneID]
        content.categoryIdentifier = category(for: message["actions"] as? [[String: Any]] ?? [])
        // Bawaan tanpa bunyi: HP sudah berbunyi sendiri. Bila dinyalakan: nada HP, atau bunyi Mac bila nada HP belum ada.
        if UserDefaults.standard.bool(forKey: Self.soundKey) {
            content.sound = FileManager.default.fileExists(atPath: Self.soundFile.path)
                ? UNNotificationSound(named: UNNotificationSoundName(Self.soundName)) : .default
        }
        // Ikon aplikasi HP tampil sebagai gambar kecil. File disalin macOS, jadi pakai nama unik.
        if let icon = (message["icon"] as? String).flatMap({ Data(base64Encoded: $0) }), !icon.isEmpty {
            let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
            if (try? icon.write(to: file)) != nil,
               let attachment = try? UNNotificationAttachment(identifier: "icon", url: file) {
                content.attachments = [attachment]
            }
        }
        // identifier = key HP: notifikasi yang diperbarui menggantikan yang lama, dan bisa dihapus saat hilang di HP.
        center.add(UNNotificationRequest(identifier: key, content: content, trigger: nil))
    }

    /// Tombol HP → kategori macOS. Tombol yang bisa diisi teks jadi kolom Balas. Selalu minta kabar saat ditutup (hapus di HP juga).
    private func category(for actions: [[String: Any]]) -> String {
        let buttons: [UNNotificationAction] = actions.compactMap { action in
            guard let index = action["index"] as? Int, let title = action["title"] as? String else { return nil }
            if action["reply"] as? Bool == true {
                return UNTextInputNotificationAction(identifier: "reply:\(index)", title: title, options: [],
                                                     textInputButtonTitle: "Kirim", textInputPlaceholder: "Tulis balasan")
            }
            return UNNotificationAction(identifier: "action:\(index)", title: title, options: [])
        }
        let id = "hp:" + buttons.map { "\($0.identifier)=\($0.title)" }.joined(separator: "|")
        if categories[id] == nil {
            categories[id] = UNNotificationCategory(identifier: id, actions: buttons, intentIdentifiers: [], options: .customDismissAction)
            // shortcut: notifikasi pertama dengan susunan tombol baru bisa tampil tanpa tombol bila macOS belum selesai mendaftar; tunggu getNotificationCategories bila sering terjadi.
            center.setNotificationCategories(Set(categories.values))
        }
        return id
    }

    // Keconnect sering "aktif" (menu terbuka): tetap tampilkan notifikasinya.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    /// Tombol diklik, balasan dikirim, atau notifikasi ditutup di Mac → teruskan ke HP.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        let info = response.notification.request.content.userInfo
        let action = response.actionIdentifier
        let text = (response as? UNTextInputNotificationResponse)?.userText
        completionHandler()
        if let paths = info["reveal"] as? [String] {  // file dari HP: klik atau tombol → tampilkan di Finder
            guard action != UNNotificationDismissActionIdentifier else { return }
            Task { @MainActor in NSWorkspace.shared.activateFileViewerSelecting(paths.map { URL(fileURLWithPath: $0) }) }
            return
        }
        if info["call"] as? Bool == true, let phone = info["phone"] as? String {
            guard action == "answer" || action == "decline" else { return }
            Task { @MainActor in self.send(phone, ["type": "call.\(action)"]) }
            return
        }
        guard let key = info["key"] as? String, let phone = info["phone"] as? String else { return }  // bukan notifikasi HP
        let message: [String: Any]
        if action == UNNotificationDismissActionIdentifier {
            message = ["type": "notification.dismiss", "key": key]
        } else if action.hasPrefix("reply:"), let index = Int(action.dropFirst(6)), let text, !text.isEmpty {
            message = ["type": "notification.reply", "key": key, "index": index, "text": text]
        } else if action.hasPrefix("action:"), let index = Int(action.dropFirst(7)) {
            message = ["type": "notification.action", "key": key, "index": index]
        } else {
            return  // klik biasa: notifikasi di HP dibiarkan
        }
        Task { @MainActor in self.send(phone, message) }
    }
}
