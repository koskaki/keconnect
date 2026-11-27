import Foundation

/// Pesan ke socket control scrcpy v5.0.1 (lihat app/src/control_msg.c). Semua big-endian.
public enum ControlMessage {
    public static let actionDown: UInt8 = 0, actionUp: UInt8 = 1, actionMove: UInt8 = 2
    public static let keycodeHome: Int32 = 3, keycodeAppSwitch: Int32 = 187, keycodeVolumeUp: Int32 = 24
    static let pointerFinger = UInt64(bitPattern: -2)  // SC_POINTER_ID_GENERIC_FINGER: disuntik sebagai jari

    /// Tipe 2: sentuhan jari. `width/height` harus sama dengan ukuran video saat ini, kalau tidak server mengabaikannya.
    public static func touch(action: UInt8, x: Int32, y: Int32, width: UInt16, height: UInt16) -> Data {
        var d = Data([2, action])
        d.be(pointerFinger)
        d.position(x, y, width, height)
        d.be(action == actionUp ? UInt16(0) : 0xffff)  // tekanan 0 atau 1.0
        d.be(UInt32(0)); d.be(UInt32(0))              // action button, buttons (jari: 0)
        return d
    }

    /// Tipe 3: scroll. Nilai dalam "takik roda" (±16 maks), boleh pecahan.
    public static func scroll(x: Int32, y: Int32, width: UInt16, height: UInt16, h: Float, v: Float) -> Data {
        var d = Data([3])
        d.position(x, y, width, height)
        d.be(UInt16(bitPattern: i16fp(h / 16)))
        d.be(UInt16(bitPattern: i16fp(v / 16)))
        d.be(UInt32(0))
        return d
    }

    /// Tipe 4: Back (atau nyalakan layar bila mati).
    public static func backOrScreenOn(action: UInt8) -> Data { Data([4, action]) }

    /// Tipe 0: tombol Android (mis. Home). `repeat` > 0 saat tombol ditahan.
    public static func keycode(action: UInt8, _ code: Int32, repeat repeatCount: UInt32 = 0) -> Data {
        var d = Data([0, action])
        d.be(UInt32(bitPattern: code)); d.be(repeatCount); d.be(UInt32(0))  // metastate 0
        return d
    }

    /// Tipe 1: ketik teks. Server membatasi 300 byte; dipotong di batas huruf agar UTF-8 tetap utuh.
    public static func text(_ string: String) -> Data {
        var bytes = Data()
        for ch in string {
            let b = Data(String(ch).utf8)
            if bytes.count + b.count > 300 { break }
            bytes += b
        }
        var d = Data([1])
        d.be(UInt32(bytes.count))
        return d + bytes
    }

    /// Tipe 9: isi clipboard HP (tanpa menempel, tanpa minta balasan). Server membatasi 256 KB − 14 byte.
    public static func setClipboard(_ string: String) -> Data {
        var bytes = Data()
        for ch in string {
            let b = Data(String(ch).utf8)
            if bytes.count + b.count > (1 << 18) - 14 { break }
            bytes += b
        }
        var d = Data([9])
        d.be(UInt64(0))      // sequence 0 = tidak perlu ack
        d.append(0)          // paste = false
        d.be(UInt32(bytes.count))
        return d + bytes
    }

    /// Tipe 5: buka panel notifikasi. Tipe 11: putar layar HP.
    public static let expandNotifications = Data([5]), rotate = Data([11])

    /// Tipe 10: layar fisik HP nyala/mati (mirroring tetap jalan).
    public static func displayPower(on: Bool) -> Data { Data([10, on ? 1 : 0]) }

    /// Tombol Mac (kode virtual) → keycode Android, untuk tombol yang bukan huruf.
    public static func androidKeycode(macKeyCode: UInt16) -> Int32? {
        [36: 66, 76: 66,          // Return, Enter numpad → ENTER
         51: 67, 117: 112,        // Backspace → DEL, Delete → FORWARD_DEL
         123: 21, 124: 22, 125: 20, 126: 19,  // panah kiri, kanan, bawah, atas
         48: 61, 53: 111,         // Tab, Esc
         115: 122, 119: 123, 116: 92, 121: 93,  // Home, End, Page Up, Page Down
        ][macKeyCode]
    }

    static func i16fp(_ f: Float) -> Int16 {
        let i = Int32(max(-1, min(1, f)) * 32768)
        return Int16(min(i, 0x7fff))
    }
}

extension Data {
    mutating func be<T: FixedWidthInteger>(_ v: T) { Swift.withUnsafeBytes(of: v.bigEndian) { append(contentsOf: $0) } }
    mutating func position(_ x: Int32, _ y: Int32, _ w: UInt16, _ h: UInt16) {
        be(UInt32(bitPattern: x)); be(UInt32(bitPattern: y)); be(w); be(h)
    }
}
