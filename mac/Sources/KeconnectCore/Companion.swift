import Foundation

/// Baris `hello` pertama dari aplikasi HP → id HP pemilik token, atau nil bila ditolak (tanpa token / token salah / bukan hello).
/// `tokens`: id HP → token rahasia yang dikirim Mac lewat adb.
public func companionAuth(hello line: Data, tokens: [String: String]) -> String? {
    guard let json = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
          json["type"] as? String == "hello",
          let token = json["token"] as? String, !token.isEmpty else { return nil }
    return tokens.first { constantTimeEqual($0.value, token) }?.key
}

/// Bandingkan rahasia tanpa bocor lewat lama waktu pembandingan.
func constantTimeEqual(_ a: String, _ b: String) -> Bool {
    let x = Array(a.utf8), y = Array(b.utf8)
    guard x.count == y.count else { return false }
    return zip(x, y).reduce(0) { $0 | ($1.0 ^ $1.1) } == 0
}

/// `versionCode` aplikasi dari `adb shell dumpsys package <paket>`; nil = belum terpasang.
public func installedVersionCode(fromDumpsys output: String) -> Int? {
    guard let range = output.range(of: #"versionCode=(\d+)"#, options: .regularExpression) else { return nil }
    return Int(output[range].dropFirst("versionCode=".count))
}
