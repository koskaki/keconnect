import Foundation

public struct DeviceEntry: Equatable {
    public let serial: String
    public let state: String   // "device", "unauthorized", "offline", ...
    public init(serial: String, state: String) { self.serial = serial; self.state = state }

    /// Serial berbentuk ip:port atau nama mDNS berarti tersambung lewat Wi-Fi.
    public var isWireless: Bool { serial.contains(":") || serial.contains("._adb-tls-") }
}

/// Membaca output `adb track-devices`: tiap pesan = 4 digit heksadesimal panjang + daftar "serial\tstate\n".
public struct TrackDevicesParser {
    private var buffer = Data()
    public init() {}

    /// Mengembalikan setiap daftar perangkat lengkap yang sudah diterima.
    public mutating func feed(_ data: Data) -> [[DeviceEntry]] {
        buffer.append(data)
        var lists: [[DeviceEntry]] = []
        while buffer.count >= 4 {
            guard let length = Int(String(decoding: buffer.prefix(4), as: UTF8.self), radix: 16) else {
                buffer.removeAll()  // data rusak: buang, pesan berikutnya membawa daftar lengkap lagi
                break
            }
            guard buffer.count >= 4 + length else { break }
            lists.append(Self.parseList(String(decoding: buffer.dropFirst(4).prefix(length), as: UTF8.self)))
            buffer = Data(buffer.dropFirst(4 + length))
        }
        return lists
    }

    public static func parseList(_ text: String) -> [DeviceEntry] {
        text.split(separator: "\n").compactMap { line in
            let parts = line.split(separator: "\t")
            guard parts.count >= 2 else { return nil }
            return DeviceEntry(serial: String(parts[0]), state: String(parts[1]).trimmingCharacters(in: .whitespaces))
        }
    }
}

/// IP Wi-Fi HP dari output `ip route` (baris `wlan…` dengan `src <ip>`). Data seluler (ccmni/rmnet) diabaikan.
public func wifiAddress(fromIPRoute output: String) -> String? {
    for line in output.split(separator: "\n") where line.contains(" dev wlan") {
        let words = line.split(separator: " ")
        if let i = words.firstIndex(of: "src"), i + 1 < words.count { return String(words[i + 1]) }
    }
    return nil
}

/// Baterai HP dari `adb shell dumpsys battery`.
public struct BatteryInfo: Equatable {
    public let level: Int
    public let charging: Bool  // status 2 = mengisi, 5 = penuh (masih dicolok)
    public init(level: Int, charging: Bool) { self.level = level; self.charging = charging }

    public static func parse(_ output: String) -> BatteryInfo? {
        var values: [String: String] = [:]
        for line in output.split(separator: "\n") {
            let parts = line.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            if parts.count == 2 { values[parts[0]] = parts[1] }
        }
        guard let level = values["level"].flatMap(Int.init) else { return nil }
        return BatteryInfo(level: level, charging: ["2", "5"].contains(values["status"]))
    }
}
