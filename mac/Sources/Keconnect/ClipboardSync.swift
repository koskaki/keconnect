import AppKit
import KeconnectCore

/// Clipboard bersama Mac ⇄ HP. HP→Mac lewat `received`, Mac→HP dengan memantau `changeCount` tiap 0,3 detik.
/// Anti memantul: teks terakhir yang lewat (ke arah mana pun) diingat dan tidak dikirim balik.
@MainActor
final class ClipboardSync {
    static let key = "sharedClipboard"
    var send: (Data) -> Void = { _ in }
    /// Gambar (PNG/JPEG) ke HP lewat aplikasi pendamping. scrcpy hanya membawa teks.
    var sendImage: (Data) -> Void = { _ in }
    private var lastText: String?
    private var changeCount = NSPasteboard.general.changeCount
    private var timer: Timer?

    private var enabled: Bool { UserDefaults.standard.object(forKey: Self.key) as? Bool ?? true }

    init() {
        let timer = Timer(timeInterval: 0.3, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// Teks baru di clipboard HP.
    func received(_ text: String) {
        guard enabled, text != lastText else { return }
        lastText = text
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        changeCount = pasteboard.changeCount  // perubahan ini dari HP, jangan dikirim balik
    }

    /// Gambar dari HP (screenshot baru di HP).
    func receivedImage(_ data: Data) {
        guard enabled, let image = NSImage(data: data) else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.writeObjects([image])
        changeCount = pasteboard.changeCount
        lastText = nil
    }

    /// Gambar di clipboard Mac sebagai PNG (JPEG bila terlalu besar untuk jalur pendamping, batas 8 MB per pesan).
    /// File yang disalin di Finder ikut membawa gambar ikon → dilewati.
    static func imageData(_ pasteboard: NSPasteboard) -> Data? {
        guard !(pasteboard.types ?? []).contains(.fileURL),
              let raw = pasteboard.data(forType: .png) ?? pasteboard.data(forType: .tiff),
              let rep = NSBitmapImageRep(data: raw) else { return nil }
        let png = pasteboard.data(forType: .png) ?? rep.representation(using: .png, properties: [:])
        if let png, png.count < 5 << 20 { return png }
        return rep.representation(using: .jpeg, properties: [.compressionFactor: 0.85]).flatMap { $0.count < 5 << 20 ? $0 : nil }
    }

    private func poll() {
        let pasteboard = NSPasteboard.general
        guard pasteboard.changeCount != changeCount else { return }
        changeCount = pasteboard.changeCount
        // Kata sandi dari pengelola sandi ditandai "concealed": jangan dikirim ke HP.
        guard enabled, !(pasteboard.types ?? []).contains(NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")) else { return }
        guard let text = pasteboard.string(forType: .string) else {
            if let image = Self.imageData(pasteboard) { lastText = nil; sendImage(image) }
            return
        }
        guard text != lastText else { return }
        lastText = text
        // shortcut: copy di Mac saat HP belum tersambung tidak dikirim belakangan; tambahkan antrean bila diminta.
        send(ControlMessage.setClipboard(text))
    }
}
