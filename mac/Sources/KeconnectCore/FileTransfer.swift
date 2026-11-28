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
