import Foundation


/// Membungkus teks jadi satu argumen aman untuk `adb shell` (nama file bisa berisi spasi, kutip, `$`, `;`).
public func shellQuote(_ text: String) -> String {
    "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'"
}

/// Pesan ramah dari output `adb install`; nil = berhasil.
public func installError(_ output: String) -> String? {
    if output.contains("Success") { return nil }
    if output.contains("INSTALL_FAILED_USER_RESTRICTED") || output.contains("INSTALL_FAILED_ABORTED") {
        return "ditolak HP. Nyalakan \"Instal via USB\" di Opsi Pengembang, atau ketuk Izinkan di HP."
    }
    if output.contains("INSTALL_FAILED_UPDATE_INCOMPATIBLE") { return "versi lama di HP ditandatangani berbeda. Hapus dulu aplikasinya." }
    if output.contains("INSTALL_FAILED_INSUFFICIENT_STORAGE") { return "memori HP penuh." }
    let reason = output.split(separator: "\n").last { $0.contains("Failure") || $0.contains("error") }
    return reason.map(String.init) ?? "gagal."
}

/// Nama file kiriman HP yang aman disimpan: tanpa folder ("../", "/"), tanpa nama tersembunyi/kosong.
public func safeFileName(_ name: String) -> String {
    let base = name.split(whereSeparator: { $0 == "/" || $0 == "\\" || $0 == ":" }).last.map(String.init) ?? ""
    let trimmed = base.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".")))
    return trimmed.isEmpty ? "file" : String(trimmed.prefix(200))
}

/// Teks berisi satu link http(s) saja → link itu (dibuka di browser). Selain itu nil (teks biasa).
public func singleWebURL(_ text: String) -> URL? {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.contains(where: \.isWhitespace), let url = URL(string: trimmed),
          let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https", url.host != nil else { return nil }
    return url
}
