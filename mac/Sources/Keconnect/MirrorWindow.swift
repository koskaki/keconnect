import AppKit

/// Jendela berisi layar HP. Rasio terkunci sesuai layar HP; menutupnya memanggil `onClose`.
@MainActor
final class MirrorWindow: NSObject, NSWindowDelegate {
    var onClose: (() -> Void)?
    private let window: NSWindow
    let input = InputView()
    private var closed = false
    private var sized = false

    init(title: String) {
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 360, height: 780),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable],
                          backing: .buffered, defer: false)
        super.init()
        window.contentView = input
        input.registerForDraggedTypes([.fileURL])
        window.title = title
        window.backgroundColor = .black
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(input)  // ketikan keyboard langsung ke HP
    }

    /// Pasang layar video sesi (baru). Layer di-set sebelum wantsLayer = view memakai layer kita apa adanya.
    func show(_ layer: CALayer) {
        input.layer = layer
        input.wantsLayer = true
    }

    /// Ukuran layar HP (piksel video) diketahui: kunci rasio, dan pertama kali sesuaikan agar pas di layar Mac.
    func fit(width: Int, height: Int) {
        let ratio = NSSize(width: width, height: height)
        input.videoSize = ratio
        window.contentAspectRatio = ratio
        let visible = (window.screen ?? NSScreen.main)?.visibleFrame.size ?? NSSize(width: 1440, height: 900)
        let current = window.contentRect(forFrameRect: window.frame).size
        // Pertama kali: tinggi 85% layar. Setelahnya (rotasi): pertahankan sisi terpanjang jendela.
        let longest = sized ? max(current.width, current.height) : visible.height * 0.85
        var scale = longest / max(ratio.width, ratio.height)
        scale = min(scale, visible.width * 0.9 / ratio.width, visible.height * 0.9 / ratio.height)
        window.setContentSize(NSSize(width: (ratio.width * scale).rounded(), height: (ratio.height * scale).rounded()))
        if !sized { window.center() }
        sized = true
    }

    /// Keterangan kecil di bawah judul, mis. "Menyambung ulang…". Kosong = hilang.
    func setStatus(_ text: String) { window.subtitle = text }

    func close() {
        guard !closed else { return }
        window.close()
    }

    func windowWillClose(_ notification: Notification) {
        closed = true
        onClose?()
    }
}
