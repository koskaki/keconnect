import AppKit
import AVFoundation
import KeconnectCore

/// View berisi layar HP yang menerjemahkan mouse/trackpad Mac jadi sentuhan di HP.
/// Klik = tap, klik-geser = swipe, scroll dua jari = scroll, klik kanan = Back, klik tengah = Home.
/// Keyboard: huruf/simbol → ketik teks, tombol khusus → keycode, ⌘+huruf → pintasan.
@MainActor
final class InputView: NSView {
    var send: (Data) -> Void = { _ in }
    var onDropFiles: ([URL]) -> Void = { _ in }
    var videoSize = CGSize.zero
    private var screenOn = true

    /// Pintasan ⌘ + huruf. Juga ditampilkan di menu "Pintasan keyboard".
    static let shortcuts: [(key: String, label: String)] = [
        ("b", "Kembali (Back)"), ("h", "Beranda (Home)"), ("s", "Aplikasi terbaru"),
        ("n", "Panel notifikasi"), ("o", "Layar HP mati / nyala"), ("r", "Putar layar"),
    ]
    private let scrollSpeed: CGFloat = 0.1  // poin trackpad → takik roda Android (sama dengan SDL/scrcpy)

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }  // klik pertama langsung jadi tap
    override var acceptsFirstResponder: Bool { true }

    // ⌘+huruf ditangkap di sini, sebelum macOS memakainya (mis. ⌘H = sembunyikan aplikasi).
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.type == .keyDown,
              event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
              let key = event.charactersIgnoringModifiers?.lowercased() else { return false }
        let press = { (msg: (UInt8) -> Data) in
            self.send(msg(ControlMessage.actionDown)); self.send(msg(ControlMessage.actionUp))
        }
        switch key {
        case "b": press { ControlMessage.backOrScreenOn(action: $0) }
        case "h": press { ControlMessage.keycode(action: $0, ControlMessage.keycodeHome) }
        case "s": press { ControlMessage.keycode(action: $0, ControlMessage.keycodeAppSwitch) }
        case "n": send(ControlMessage.expandNotifications)
        case "o": screenOn.toggle(); send(ControlMessage.displayPower(on: screenOn))
        case "r": send(ControlMessage.rotate)
        default: return false  // ⌘W, ⌘Q, dll. tetap milik Mac
        }
        return true
    }

    override func keyDown(with event: NSEvent) {
        if let code = ControlMessage.androidKeycode(macKeyCode: event.keyCode) {
            send(ControlMessage.keycode(action: ControlMessage.actionDown, code, repeat: event.isARepeat ? 1 : 0))
        } else if event.modifierFlags.intersection([.command, .control]).isEmpty,
                  // Buang karakter kontrol dan karakter tombol fungsi Mac (F1, dll. = U+F700–F8FF).
                  let text = event.characters?.filter({ $0.unicodeScalars.allSatisfy { $0.value >= 32 && $0.value != 127 && !(0xF700...0xF8FF).contains($0.value) } }),
                  !text.isEmpty {
            // shortcut: tanpa IME/dead key (mis. aksen ´+e); cukup untuk huruf Latin, upgrade ke NSTextInputClient bila perlu.
            send(ControlMessage.text(text))
        }
    }

    override func keyUp(with event: NSEvent) {
        if let code = ControlMessage.androidKeycode(macKeyCode: event.keyCode) {
            send(ControlMessage.keycode(action: ControlMessage.actionUp, code))
        }
    }

    override func mouseDown(with event: NSEvent) { touch(ControlMessage.actionDown, event) }
    override func mouseDragged(with event: NSEvent) { touch(ControlMessage.actionMove, event) }
    override func mouseUp(with event: NSEvent) { touch(ControlMessage.actionUp, event) }

    override func rightMouseDown(with event: NSEvent) { send(ControlMessage.backOrScreenOn(action: ControlMessage.actionDown)) }
    override func rightMouseUp(with event: NSEvent) { send(ControlMessage.backOrScreenOn(action: ControlMessage.actionUp)) }

    override func otherMouseDown(with event: NSEvent) {
        if event.buttonNumber == 2 { send(ControlMessage.keycode(action: ControlMessage.actionDown, ControlMessage.keycodeHome)) }
    }
    override func otherMouseUp(with event: NSEvent) {
        if event.buttonNumber == 2 { send(ControlMessage.keycode(action: ControlMessage.actionUp, ControlMessage.keycodeHome)) }
    }

    override func scrollWheel(with event: NSEvent) {
        guard let (x, y, w, h) = map(event) else { return }
        // Trackpad: delta dalam poin (halus). Mouse biasa: delta dalam takik, langsung dipakai.
        let k = event.hasPreciseScrollingDeltas ? scrollSpeed : 1
        let dx = Float(-event.scrollingDeltaX * k), dy = Float(event.scrollingDeltaY * k)
        guard dx != 0 || dy != 0 else { return }
        send(ControlMessage.scroll(x: x, y: y, width: w, height: h, h: dx, v: dy))
    }

    private func touch(_ action: UInt8, _ event: NSEvent) {
        guard let (x, y, w, h) = map(event) else { return }
        send(ControlMessage.touch(action: action, x: x, y: y, width: w, height: h))
    }

    /// Titik di jendela → piksel di frame video HP (memperhitungkan bingkai hitam bila rasio sedikit beda).
    private func map(_ event: NSEvent) -> (Int32, Int32, UInt16, UInt16)? {
        guard videoSize.width > 0 else { return nil }
        let rect = AVMakeRect(aspectRatio: videoSize, insideRect: bounds)
        let p = convert(event.locationInWindow, from: nil)
        let fx = min(max((p.x - rect.minX) / rect.width, 0), 1)
        let fy = min(max((rect.maxY - p.y) / rect.height, 0), 1)  // NSView: y dari bawah; HP: y dari atas
        let w = videoSize.width, h = videoSize.height
        return (Int32(fx * (w - 1)), Int32(fy * (h - 1)), UInt16(w), UInt16(h))
    }

    // File diseret ke layar HP → kirim ke HP.
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { sender.fileURLs.isEmpty ? [] : .copy }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        onDropFiles(sender.fileURLs)
        return true
    }
}
