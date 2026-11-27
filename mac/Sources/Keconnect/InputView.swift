import AppKit
import AVFoundation
import KeconnectCore

/// View berisi layar HP yang menerjemahkan mouse/trackpad Mac jadi sentuhan di HP.
/// Klik = tap, klik-geser = swipe, scroll dua jari = scroll, klik kanan = Back, klik tengah = Home.
@MainActor
final class InputView: NSView {
    var send: (Data) -> Void = { _ in }
    var videoSize = CGSize.zero
    private let scrollSpeed: CGFloat = 0.1  // poin trackpad → takik roda Android (sama dengan SDL/scrcpy)

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }  // klik pertama langsung jadi tap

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
}
