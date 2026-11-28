import ServiceManagement
import SwiftUI

/// Kualitas mirror → resolusi maks dan bitrate scrcpy.
enum MirrorQuality: String, CaseIterable, Identifiable {
    case automatic, saver, balanced, sharp
    static let key = "mirrorQuality", fpsKey = "maxFps"
    var id: String { rawValue }

    var label: String {
        switch self {
        case .automatic: "Otomatis (Tajam lewat kabel, Seimbang lewat Wi-Fi)"
        case .saver: "Hemat"
        case .balanced: "Seimbang"
        case .sharp: "Tajam"
        }
    }

    static var current: MirrorQuality { MirrorQuality(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .automatic }

    /// Argumen scrcpy-server untuk video.
    func serverArgs(wireless: Bool) -> [String] {
        let fps = UserDefaults.standard.object(forKey: Self.fpsKey) as? Int ?? 60
        let (size, bitrate) = switch self {
        case .automatic: wireless ? (1600, 4_000_000) : (1920, 8_000_000)
        case .saver: (1280, 2_000_000)
        case .balanced: (1600, 4_000_000)
        case .sharp: (1920, 8_000_000)
        }
        return ["max_size=\(size)", "video_bit_rate=\(bitrate)", "max_fps=\(fps)"]
    }
}

/// Jendela Pengaturan (⌘, atau menu "Pengaturan…").
struct SettingsView: View {
    @ObservedObject var mirror: MirrorController
    @ObservedObject var notifications: PhoneNotifications
    @AppStorage(MirrorQuality.key) private var quality = MirrorQuality.automatic.rawValue
    @AppStorage(MirrorQuality.fpsKey) private var fps = 60
    @AppStorage(MirrorController.audioKey) private var audio = true
    @AppStorage(ClipboardSync.key) private var clipboard = true
    @AppStorage(DeviceManager.batteryInIconKey) private var batteryInIcon = true
    @AppStorage(PhoneNotifications.soundKey) private var notificationSound = false
    @AppStorage(PhoneNotifications.enabledKey) private var notificationsEnabled = true
    @StateObject private var login = LoginItem()  // bukan @State: macro SwiftUI tidak ada di Command Line Tools

    var body: some View {
        Form {
            Section("Layar HP") {
                Picker("Kualitas", selection: $quality) {
                    ForEach(MirrorQuality.allCases) { Text($0.label).tag($0.rawValue) }
                }
                Picker("Maks fps", selection: $fps) {
                    Text("30").tag(30)
                    Text("60").tag(60)
                }
                Toggle("Suara HP di Mac", isOn: $audio)
            }
            .onChange(of: quality) { mirror.restart() }
            .onChange(of: fps) { mirror.restart() }
            .onChange(of: audio) { mirror.restart() }
            Section("Umum") {
                Toggle("Clipboard bersama", isOn: $clipboard)
                    .onChange(of: clipboard) { mirror.updateBackground() }
                Toggle("Tampilkan baterai HP di samping ikon", isOn: $batteryInIcon)
                Toggle("Jalankan saat login", isOn: Binding(get: { login.enabled }, set: { login.set($0) }))
                if let error = login.error { Text(error).foregroundStyle(.red).font(.caption) }
            }
            Section("Notifikasi HP") {
                Toggle("Tampilkan notifikasi HP di Mac", isOn: $notificationsEnabled)
                Toggle("Bunyikan dengan nada notifikasi HP", isOn: $notificationSound)
                    .disabled(!notificationsEnabled)
            }
            if notificationsEnabled {
                Section("Aplikasi yang diteruskan") {
                    if notifications.apps.isEmpty {
                        Text("Daftar aplikasi muncul setelah aplikasi Keconnect di HP tersambung.").foregroundStyle(.secondary)
                    }
                    ForEach(notifications.apps.sorted { $0.value.localizedCompare($1.value) == .orderedAscending }, id: \.key) { package, name in
                        Toggle(name, isOn: Binding(get: { !notifications.blocked.contains(package) },
                                                   set: { notifications.setEnabled($0, package: package) }))
                    }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 460, height: 620)  // daftar aplikasi panjang: digulir di dalam jendela
    }
}

/// "Jalankan saat login" lewat SMAppService (Keconnect harus ada di /Applications).
@MainActor
final class LoginItem: ObservableObject {
    @Published private(set) var enabled = SMAppService.mainApp.status == .enabled
    @Published private(set) var error: String?

    func set(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            error = nil
        } catch {
            self.error = "Gagal: \(error.localizedDescription). Aktifkan Keconnect di Pengaturan Sistem → Umum → Item Login."
        }
        enabled = SMAppService.mainApp.status == .enabled
    }
}
