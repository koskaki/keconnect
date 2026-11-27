import Foundation

/// Pesan dari HP di socket control scrcpy v5.0.1 (server/.../DeviceMessageWriter.java).
/// Tipe 0 = clipboard (panjang 4 byte + teks UTF-8), 1 = ack clipboard (8 byte), 2 = UHID (id 2 + panjang 2 + data).
/// Hanya teks clipboard yang dikembalikan; pesan lain dilewati.
public struct DeviceMessageParser {
    private var buffer = Data()
    public init() {}

    public mutating func feed(_ data: Data) -> [String] {
        buffer.append(data)
        var texts: [String] = []
        while let type = buffer.first {
            let b = Array(buffer.prefix(5))
            let size: Int
            switch type {
            case 0:
                guard b.count >= 5 else { return texts }
                size = 5 + Int(VideoStreamParser.u32(b, 1))
            case 1: size = 9
            case 2:
                guard b.count >= 5 else { return texts }
                size = 5 + (Int(b[3]) << 8 | Int(b[4]))
            default:
                buffer = Data()  // tipe tak dikenal: aliran tidak bisa dibaca lagi
                return texts
            }
            guard buffer.count >= size else { return texts }
            if type == 0 { texts.append(String(decoding: buffer.dropFirst(5).prefix(size - 5), as: UTF8.self)) }
            buffer = Data(buffer.dropFirst(size))
        }
        return texts
    }
}
