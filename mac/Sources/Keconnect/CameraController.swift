import AppKit

/// Menu "Kamera HP": kamera HP di jendela tanpa bingkai "Keconnect Kamera", untuk ditangkap OBS (Window Capture).
/// Jalan terpisah dari mirror dan sesi latar clipboard.
@MainActor
final class CameraController: ObservableObject {
    static let facingKey = "cameraFacing", sizeKey = "cameraSize", fpsKey = "cameraFps"
    static let mirrorKey = "cameraMirror", onTopKey = "cameraOnTop", obsKey = "cameraOBS"
    private static let obsID = "com.obsproject.obs-studio"

    @Published private(set) var isOpen = false
    private var window: NSWindow?
    private var session: ScrcpySession?
    /// OBS dijalankan Keconnect (bukan dibuka sendiri oleh pengguna) → ikut ditutup saat kamera dimatikan.
    private var startedOBS = false

    func toggle(adb: ADBService, serial: String) {
        if isOpen { close() } else { open(adb: adb, serial: serial) }
    }

    /// Pengaturan kamera berubah saat jendela terbuka: buka ulang dengan pengaturan baru.
    func restart() {
        guard isOpen, let old = session else { return }
        let keepOBS = startedOBS  // OBS tetap jalan; jangan ditutup lalu dibuka lagi
        startedOBS = false
        close()
        open(adb: old.adb, serial: old.serial)
        startedOBS = keepOBS
    }

    private func open(adb: ADBService, serial: String) {
        let defaults = UserDefaults.standard
        let size = defaults.object(forKey: Self.sizeKey) as? Int ?? 1920
        let session = ScrcpySession(adb: adb, serial: serial, audio: false, camera: [
            "video_source=camera",
            "camera_facing=\(defaults.string(forKey: Self.facingKey) ?? "back")",
            "max_size=\(size)",  // sisi terpanjang: 1280 = 720p, 1920 = 1080p
            "camera_fps=\(defaults.object(forKey: Self.fpsKey) as? Int ?? 30)",
            "video_bit_rate=8000000",
        ])

        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 960, height: 540),
                              styleMask: [.borderless, .resizable], backing: .buffered, defer: false)
        window.title = "Keconnect Kamera"  // nama yang dipilih di OBS
        window.backgroundColor = .black
        window.isMovableByWindowBackground = true  // tanpa bingkai: geser dari mana saja
        window.isReleasedWhenClosed = false
        window.level = defaults.bool(forKey: Self.onTopKey) ? .floating : .normal
        let view = NSView()
        view.layer = session.renderer.layer
        view.wantsLayer = true
        window.contentView = view
        if defaults.bool(forKey: Self.mirrorKey) {
            session.renderer.layer.setAffineTransform(CGAffineTransform(scaleX: -1, y: 1))
        }
        window.center()
        window.orderFrontRegardless()

        session.onVideoSize = { [weak window] w, h in
            guard let window else { return }
            window.contentAspectRatio = NSSize(width: w, height: h)
            let height = min(CGFloat(h), (window.screen?.visibleFrame.height ?? 900) * 0.6)
            window.setContentSize(NSSize(width: (height * CGFloat(w) / CGFloat(h)).rounded(), height: height.rounded()))
        }
        session.onStop = { [weak self, weak session] in
            guard let self, self.session === session else { return }
            let message = session?.status ?? ""
            self.close()
            if !message.isEmpty { self.showError(message) }
        }
        self.window = window
        self.session = session
        isOpen = true
        session.start()
        // Jendela kamera harus sudah ada saat OBS mulai, agar Window Capture langsung menemukannya.
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in self?.startOBS() }
    }

    /// Jalankan OBS di latar dengan kamera virtual langsung menyala. Zoom/Meet cukup memilih "OBS Virtual Camera" sekali.
    private func startOBS() {
        guard isOpen, UserDefaults.standard.object(forKey: Self.obsKey) as? Bool ?? true,
              NSRunningApplication.runningApplications(withBundleIdentifier: Self.obsID).isEmpty,
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Self.obsID) else { return }
        let config = NSWorkspace.OpenConfiguration()
        config.arguments = ["--startvirtualcam", "--minimize-to-tray"]
        config.activates = false
        NSWorkspace.shared.openApplication(at: url, configuration: config)
        startedOBS = true
    }

    private func close() {
        session?.onStop = nil
        session?.stop()
        session = nil
        window?.close()
        window = nil
        isOpen = false
        if startedOBS {
            startedOBS = false
            NSRunningApplication.runningApplications(withBundleIdentifier: Self.obsID).forEach { $0.terminate() }
        }
    }

    private func showError(_ message: String) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Kamera HP berhenti"
        alert.informativeText = message + "\n\nKamera HP butuh Android 12 atau lebih baru."
        alert.runModal()
    }
}
