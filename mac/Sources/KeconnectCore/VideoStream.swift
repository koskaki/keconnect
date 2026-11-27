import Foundation

/// Kejadian di socket video scrcpy-server (protokol v5.0.1, lihat app/src/demuxer.c di sumber scrcpy).
public enum VideoEvent: Equatable {
    case deviceName(String)
    case codec(UInt32)
    case session(width: Int, height: Int)
    case packet(config: Bool, keyFrame: Bool, pts: UInt64, data: Data)
}

public enum VideoCodecID {
    public static let h264: UInt32 = 0x6832_3634  // "h264"
    public static let aac: UInt32 = 0x0061_6163    // "aac"
    /// Codec id 0 di socket audio = HP tidak bisa merekam suara (mis. Android < 11); 1 = error konfigurasi.
    public static let disabled: UInt32 = 0, error: UInt32 = 1
    public static func name(_ id: UInt32) -> String {
        switch id {
        case 0x6832_3634: return "H.264"
        case 0x6832_3635: return "H.265"
        case 0x0061_7631: return "AV1"
        case 0x0061_6163: return "AAC"
        default: return String(format: "0x%08x", id)
        }
    }
}

/// Urutan: nama perangkat (64 byte) → codec id (4 byte) → header 12 byte berulang.
/// Header dengan bit tertinggi = 1 adalah paket session (lebar, tinggi), selain itu paket media + isinya.
/// Socket audio sama, hanya tanpa nama perangkat (`deviceName: false`) dan tanpa paket session.
public struct VideoStreamParser {
    private enum Stage { case deviceName, codec, header }
    private var stage: Stage
    private var buffer = Data()
    public init(deviceName: Bool = true) { stage = deviceName ? .deviceName : .codec }

    public mutating func feed(_ data: Data) -> [VideoEvent] {
        buffer.append(data)
        var events: [VideoEvent] = []
        while true {
            switch stage {
            case .deviceName:
                guard let bytes = take(64) else { return events }
                let name = bytes.prefix { $0 != 0 }
                events.append(.deviceName(String(decoding: name, as: UTF8.self)))
                stage = .codec
            case .codec:
                guard let bytes = take(4) else { return events }
                events.append(.codec(Self.u32(bytes, 0)))
                stage = .header
            case .header:
                guard buffer.count >= 12 else { return events }
                let header = Array(buffer.prefix(12))
                if header[0] & 0x80 != 0 {
                    _ = take(12)
                    events.append(.session(width: Int(Self.u32(header, 4)), height: Int(Self.u32(header, 8))))
                } else {
                    let length = Int(Self.u32(header, 8))
                    guard buffer.count >= 12 + length else { return events }
                    _ = take(12)
                    let ptsFlags = Self.u64(header)
                    events.append(.packet(config: ptsFlags & (1 << 62) != 0,
                                          keyFrame: ptsFlags & (1 << 61) != 0,
                                          pts: ptsFlags & ((1 << 61) - 1),
                                          data: Data(take(length)!)))
                }
            }
        }
    }

    private mutating func take(_ n: Int) -> [UInt8]? {
        guard buffer.count >= n else { return nil }
        let bytes = Array(buffer.prefix(n))
        buffer = Data(buffer.dropFirst(n))
        return bytes
    }

    static func u32(_ b: [UInt8], _ i: Int) -> UInt32 {
        UInt32(b[i]) << 24 | UInt32(b[i + 1]) << 16 | UInt32(b[i + 2]) << 8 | UInt32(b[i + 3])
    }
    static func u64(_ b: [UInt8]) -> UInt64 { UInt64(u32(b, 0)) << 32 | UInt64(u32(b, 4)) }
}

/// Menerjemahkan log scrcpy-server ke pesan yang mudah dipahami. nil = tidak perlu ditampilkan.
public func friendlyServerError(_ line: String) -> String? {
    // Server menulis dua baris ERROR untuk kasus ini; keduanya dipetakan ke pesan yang sama agar tidak saling menimpa.
    if line.contains("INJECT_EVENTS") || line.contains("USB debugging (Security Settings)") {
        return "HP menolak kontrol dari Mac. Di HP: Setelan → Setelan tambahan → Opsi pengembang → nyalakan \"Debugging USB (Setelan keamanan)\", restart HP, lalu coba lagi."
    }
    if line.contains("ERROR:") {
        return "Mesin mirroring di HP error: " + line.components(separatedBy: "ERROR:").last!.trimmingCharacters(in: .whitespaces)
    }
    return nil
}

/// Memecah data H.264 Annex-B (dipisah start code 00 00 01 / 00 00 00 01) menjadi NAL unit tanpa start code.
public func annexBUnits(_ data: Data) -> [Data] {
    let b = [UInt8](data)
    var units: [Data] = []
    var start = -1
    var i = 0
    func close(_ end: Int) {
        var end = end
        if end > start, b[end - 1] == 0 { end -= 1 }  // nol pertama milik start code 4 byte
        if start >= 0, end > start { units.append(Data(b[start..<end])) }
    }
    while i + 2 < b.count {
        if b[i] == 0, b[i + 1] == 0, b[i + 2] == 1 {
            close(i)
            i += 3
            start = i
        } else {
            i += 1
        }
    }
    if start >= 0, start < b.count { units.append(Data(b[start...])) }
    return units
}

/// Format AVCC yang dibutuhkan decoder Apple: tiap NAL unit diawali panjangnya (4 byte big-endian).
public func avcc(_ units: [Data]) -> Data {
    var out = Data()
    for unit in units {
        let n = UInt32(unit.count)
        out += [UInt8(n >> 24), UInt8(n >> 16 & 0xff), UInt8(n >> 8 & 0xff), UInt8(n & 0xff)]
        out += unit
    }
    return out
}

/// AudioSpecificConfig (paket config AAC dari scrcpy) → magic cookie ESDS untuk AudioQueue.
/// AudioQueue menolak ASC mentah (`!dat`), tapi menerima ASC yang dibungkus ES_Descriptor MPEG-4.
public func aacMagicCookie(_ asc: Data) -> Data {
    let dsi = [0x05, UInt8(asc.count)] + Array(asc)                                    // DecoderSpecificInfo
    let dcd = [0x04, UInt8(13 + dsi.count), 0x40, 0x15] + Array(repeating: 0, count: 11) + dsi  // AAC, audio
    return Data([0x03, UInt8(3 + dcd.count + 3), 0, 0, 0] + dcd + [0x06, 0x01, 0x02])  // ES_Descriptor + SLConfig
}
