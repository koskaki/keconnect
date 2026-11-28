import Foundation
import UserNotifications

/// Notifikasi HP (dari aplikasi pendamping) → notifikasi asli macOS. Aplikasi bisa dimatikan satu per satu di Pengaturan.
@MainActor
final class PhoneNotifications: ObservableObject {
    private static let appsKey = "phoneApps", blockedKey = "blockedPhoneApps"
    static let soundKey = "phoneNotificationSound"

    /// Aplikasi HP yang pernah mengirim notifikasi: paket → nama. Untuk daftar di Pengaturan.
    @Published private(set) var apps: [String: String] = UserDefaults.standard.dictionary(forKey: appsKey) as? [String: String] ?? [:] {
        didSet { UserDefaults.standard.set(apps, forKey: Self.appsKey) }
    }
    @Published private(set) var blocked: Set<String> = Set(UserDefaults.standard.stringArray(forKey: blockedKey) ?? []) {
        didSet { UserDefaults.standard.set(Array(blocked), forKey: Self.blockedKey) }
    }
    private let center = UNUserNotificationCenter.current()

    init() {
        center.requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    func setEnabled(_ enabled: Bool, package: String) {
        if enabled { blocked.remove(package) } else { blocked.insert(package) }
    }

    /// Pesan dari HP yang sudah lolos token.
    func handle(_ message: [String: Any]) {
        switch message["type"] as? String {
        case "notification.posted": posted(message)
        case "notification.removed":
            if let key = message["key"] as? String { center.removeDeliveredNotifications(withIdentifiers: [key]) }
        default: break
        }
    }

    private func posted(_ message: [String: Any]) {
        guard let key = message["key"] as? String, let package = message["package"] as? String else { return }
        let app = message["app"] as? String ?? package
        if apps[package] != app { apps[package] = app }
        guard !blocked.contains(package) else { return }

        let content = UNMutableNotificationContent()
        let title = message["title"] as? String ?? ""
        content.title = title.isEmpty ? app : title
        if !title.isEmpty { content.subtitle = app }
        content.body = message["text"] as? String ?? ""
        content.threadIdentifier = package  // dikelompokkan per aplikasi di Pusat Notifikasi
        // Bawaan tanpa bunyi: HP sudah berbunyi sendiri, bunyi ganda terasa aneh.
        if UserDefaults.standard.bool(forKey: Self.soundKey) { content.sound = .default }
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
}
