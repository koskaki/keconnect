import Foundation
import Combine

/// Kontrol Mac dari aplikasi HP: HP mengirim `mac.set {key, value}`, Mac mengirim balik `mac.state` setiap ada perubahan.
/// Hanya sakelar utama. Setelan detail (kualitas, fps, resolusi kamera, OBS) tetap di Mac.
@MainActor
final class PhoneRemote {
    private let devices: DeviceManager
    private let mirror: MirrorController
    private let camera: CameraController
    private let companion: CompanionServer
    private var watch: AnyCancellable?
    private var last: NSDictionary?

    init(devices: DeviceManager, mirror: MirrorController, camera: CameraController, companion: CompanionServer) {
        self.devices = devices
        self.mirror = mirror
        self.camera = camera
        self.companion = companion
        companion.onCommand = { [weak self] in self?.handle($0) }
        companion.onPhoneConnected = { [weak self] in self?.last = nil; self?.push() }
        // Clipboard gambar (Part 20b): scrcpy hanya teks, gambar lewat aplikasi pendamping.
        mirror.clipboard.sendImage = { [weak companion] in
            companion?.broadcast(["type": "clipboard.image", "data": $0.base64EncodedString()])
        }
        watch = Publishers.Merge3(
            mirror.objectWillChange.map { _ in () },
            camera.objectWillChange.map { _ in () },
            NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification).map { _ in () }
        )
        .debounce(for: .milliseconds(300), scheduler: DispatchQueue.main)
        .sink { [weak self] in self?.push() }
    }

    private func flag(_ key: String) -> Bool { UserDefaults.standard.object(forKey: key) as? Bool ?? true }

    private var state: [String: Any] {
        ["mirror": mirror.isOpen, "camera": camera.isOpen,
         "cameraFacing": UserDefaults.standard.string(forKey: CameraController.facingKey) ?? "back",
         "audio": flag(MirrorController.audioKey), "clipboard": flag(ClipboardSync.key),
         "notifications": flag(PhoneNotifications.enabledKey)]
    }

    /// Kirim hanya bila berubah (UserDefaults berubah sering untuk hal lain).
    private func push() {
        let now = state as NSDictionary
        guard now != last else { return }
        last = now
        companion.broadcast(["type": "mac.state"].merging(state) { a, _ in a })
    }

    private func handle(_ message: [String: Any]) {
        if message["type"] as? String == "clipboard.image" {
            if let text = message["data"] as? String, let data = Data(base64Encoded: text) { mirror.clipboard.receivedImage(data) }
            return
        }
        if message["type"] as? String == "phone.pause" {
            // Diputus dari HP: tutup layar/kamera, lalu Mac berhenti memakai HP ini (sesi latar ikut berhenti).
            if let phone = devices.phones.first(where: { $0.state == "device" }) {
                if mirror.isOpen { mirror.toggle(adb: devices.adb, serial: phone.serial, title: "") }
                if camera.isOpen { camera.toggle(adb: devices.adb, serial: phone.serial) }
                devices.setPaused(phone.phoneID, true)
            }
            return
        }
        guard let key = message["key"] as? String, let phone = devices.phones.first(where: { $0.state == "device" }) else { return }
        let on = message["value"] as? Bool ?? false
        let defaults = UserDefaults.standard
        switch key {
        case "mirror" where on != mirror.isOpen: mirror.toggle(adb: devices.adb, serial: phone.serial, title: phone.name ?? "HP")
        case "camera" where on != camera.isOpen: camera.toggle(adb: devices.adb, serial: phone.serial)
        case "cameraFacing":
            guard let facing = message["value"] as? String, ["back", "front"].contains(facing) else { return }
            defaults.set(facing, forKey: CameraController.facingKey)
            camera.restart()
        case "audio": defaults.set(on, forKey: MirrorController.audioKey); mirror.restart()
        case "clipboard": defaults.set(on, forKey: ClipboardSync.key); mirror.updateBackground()
        case "notifications": defaults.set(on, forKey: PhoneNotifications.enabledKey)
        default: return
        }
        push()
    }
}
