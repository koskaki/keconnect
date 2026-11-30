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
    @ObservedObject var devices: DeviceManager
    @ObservedObject var mirror: MirrorController
    @ObservedObject var camera: CameraController
    @ObservedObject var notifications: PhoneNotifications
    @AppStorage(MirrorQuality.key) private var quality = MirrorQuality.automatic.rawValue
    @AppStorage(MirrorQuality.fpsKey) private var fps = 60
    @AppStorage(MirrorController.audioKey) private var audio = true
    @AppStorage(ClipboardSync.key) private var clipboard = true
    @AppStorage(DeviceManager.batteryInIconKey) private var batteryInIcon = true
    @AppStorage(PhoneNotifications.soundKey) private var notificationSound = false
    @AppStorage(PhoneNotifications.enabledKey) private var notificationsEnabled = true
    @AppStorage(CameraController.facingKey) private var cameraFacing = "back"
    @AppStorage(CameraController.sizeKey) private var cameraSize = 1920
    @AppStorage(CameraController.fpsKey) private var cameraFps = 30
    @AppStorage(CameraController.mirrorKey) private var cameraMirror = false
    @AppStorage(CameraController.onTopKey) private var cameraOnTop = false
    @AppStorage(CameraController.obsKey) private var cameraOBS = true
    @StateObject private var login = LoginItem()  // bukan @State: macro SwiftUI tidak ada di Command Line Tools

    var body: some View {
        Form {
            Section("HP saya") {
                let connected = Set(devices.phones.filter { $0.state == "device" }.map(\.phoneID))
                if devices.remembered.isEmpty { Text("Belum ada HP. Colok HP ke Mac sekali.").foregroundStyle(.secondary) }
                ForEach(devices.remembered, id: \.id) { phone in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(phone.name)
                            Text(devices.primaryID == phone.id ? "HP utama" + (connected.contains(phone.id) ? " · tersambung" : "")
                                 : connected.contains(phone.id) ? "Tersambung" : "Tidak tersambung")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if devices.primaryID != phone.id { Button("Jadikan utama") { devices.setPrimary(phone.id) } }
                        Button("Lupakan", role: .destructive) { devices.forget(phone.id) }
                    }
                }
                Text("Keconnect memakai satu HP dalam satu waktu: HP utama bila tersambung. Untuk mencabut izin Wi-Fi tanpa kabel di HP: Opsi pengembang → Wireless debugging → pilih Mac ini → Lupakan.")
                    .font(.caption).foregroundStyle(.secondary)
            }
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
            .onChange(of: quality) { _ in mirror.restart() }
            .onChange(of: fps) { _ in mirror.restart() }
            .onChange(of: audio) { _ in mirror.restart() }
            Section("Kamera HP (untuk OBS/Zoom)") {
                Picker("Kamera", selection: $cameraFacing) {
                    Text("Belakang").tag("back")
                    Text("Depan").tag("front")
                }
                Picker("Resolusi", selection: $cameraSize) {
                    Text("720p").tag(1280)
                    Text("1080p").tag(1920)
                }
                Picker("Maks fps", selection: $cameraFps) {
                    Text("30").tag(30)
                    Text("60").tag(60)
                }
                Toggle("Cerminkan gambar", isOn: $cameraMirror)
                Toggle("Jendela kamera selalu di atas", isOn: $cameraOnTop)
                Toggle("Nyalakan kamera virtual OBS otomatis", isOn: $cameraOBS)
                Text("Di Zoom/Meet, pilih kamera \"OBS Virtual Camera\" sekali. Panduan: docs/KAMERA-OBS.md")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .onChange(of: cameraFacing) { _ in camera.restart() }
            .onChange(of: cameraSize) { _ in camera.restart() }
            .onChange(of: cameraFps) { _ in camera.restart() }
            .onChange(of: cameraMirror) { _ in camera.restart() }
            .onChange(of: cameraOnTop) { _ in camera.restart() }
            Section("Umum") {
                Toggle("Clipboard bersama", isOn: $clipboard)
                    .onChange(of: clipboard) { _ in mirror.updateBackground() }
                Toggle("Tampilkan baterai HP di samping ikon", isOn: $batteryInIcon)
                Toggle("Jalankan saat login", isOn: Binding(get: { login.enabled }, set: { login.set($0) }))
                if let error = login.error { Text(error).foregroundStyle(.red).font(.caption) }
            }
            Section("Pintasan di jendela layar HP") {
                ForEach(InputView.shortcuts, id: \.key) { s in
                    LabeledContent(s.label, value: "⌘\(s.key.uppercased())")
                }
                LabeledContent("Kembali (Back)", value: "Klik kanan")
                LabeledContent("Beranda (Home)", value: "Klik tengah")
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
