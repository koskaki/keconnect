// Pengecekan logika murni tanpa XCTest. Keluar dengan kode 1 bila ada yang gagal.
import Foundation
import KeconnectCore

var gagal = 0
func cek(_ kondisi: Bool, _ nama: String) {
    print(kondisi ? "✅ \(nama)" : "❌ \(nama)")
    if !kondisi { gagal += 1 }
}

// --- adb track-devices ---
do {
    var p = TrackDevicesParser()
    let satu = p.feed(Data("0018zhzhheqgpjdup7de\tdevice\n".utf8))
    cek(satu == [[DeviceEntry(serial: "zhzhheqgpjdup7de", state: "device")]], "track-devices: satu HP")

    cek(p.feed(Data("0000".utf8)) == [[]], "track-devices: daftar kosong (HP dicabut)")

    // Pesan terpotong di tengah, lalu dua pesan datang sekaligus.
    let pesan = "001e192.168.1.5:5555\tunauthorized\n0000"
    let a = p.feed(Data(pesan.prefix(10).utf8))
    let b = p.feed(Data(pesan.dropFirst(10).utf8))
    cek(a.isEmpty && b == [[DeviceEntry(serial: "192.168.1.5:5555", state: "unauthorized")], []], "track-devices: pesan terpotong")

    let dua = TrackDevicesParser.parseList("abc\tdevice\n10.0.0.2:5555\toffline\n")
    cek(dua.count == 2 && !dua[0].isWireless && dua[1].isWireless, "track-devices: dua HP, USB vs Wi-Fi")
    cek(DeviceEntry(serial: "adb-XYZ-abc._adb-tls-connect._tcp", state: "device").isWireless, "Wi-Fi via mDNS")
}

exit(gagal == 0 ? 0 : 1)
