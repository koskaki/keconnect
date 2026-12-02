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

/// Alamat "ip:port" dari `adb mdns services` (baris: nama\tjenis\tip:port) untuk jenis layanan tertentu.
/// `ip` nil = layanan pertama yang cocok. Jenis: `_adb-tls-pairing._tcp` (kode penyandingan), `_adb-tls-connect._tcp` (Wireless debugging).
/// `name` = nama layanan (dari QR penyandingan), nil = nama apa saja.
public func mdnsAddress(fromServices output: String, type: String, ip: String? = nil, name: String? = nil) -> String? {
    for line in output.split(separator: "\n") {
        let parts = line.split(separator: "\t").map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count >= 3, parts[1].hasPrefix(type), name == nil || parts[0] == name else { continue }
        if ip == nil || parts[2].hasPrefix(ip! + ":") { return parts[2] }
    }
    return nil
}

/// Alamat Wireless debugging HP dicari lewat nomor seri (nama layanan `adb-<seri>-…`), jadi tetap ketemu walau IP berubah karena pindah Wi-Fi.
public func adbTLSAddress(fromServices output: String, serial: String) -> String? {
    for line in output.split(separator: "\n") {
        let parts = line.split(separator: "\t").map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count >= 3, parts[1].hasPrefix("_adb-tls-connect._tcp"), parts[0].hasPrefix("adb-\(serial)-") else { continue }
        return parts[2]
    }
    return nil
}

/// Nomor seri asli HP dari serial adb, agar USB, ip:5555, dan Wireless debugging dikenali sebagai HP yang sama.
/// `known` = nomor seri → IP Wi-Fi terakhir. Tidak dikenali → serial adb apa adanya.
public func phoneID(adbSerial serial: String, known: [String: String]) -> String {
    let instance = serial.split(separator: ".").first.map(String.init) ?? serial
    if serial.contains("._adb-tls-"), instance.hasPrefix("adb-"), let dash = instance.lastIndex(of: "-"),
       dash > instance.index(instance.startIndex, offsetBy: 4) {
        return String(instance[instance.index(instance.startIndex, offsetBy: 4)..<dash])  // adb-<seri>-<acak>
    }
    if serial.contains(":"), let ip = serial.split(separator: ":").first, let id = known.first(where: { $0.value == ip })?.key {
        return id
    }
    return serial
}
