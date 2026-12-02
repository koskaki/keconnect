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

// --- socket video scrcpy ---
do {
    func be32(_ v: UInt32) -> [UInt8] { [UInt8(v >> 24), UInt8(v >> 16 & 0xff), UInt8(v >> 8 & 0xff), UInt8(v & 0xff)] }
    var stream: [UInt8] = Array("POCO M6 Pro".utf8) + Array(repeating: 0, count: 64 - 11)
    stream += be32(VideoCodecID.h264)
    stream += be32(0x8000_0000) + be32(1080) + be32(2400)                  // session
    stream += be32(0x4000_0000) + be32(0) + be32(3) + [1, 2, 3]            // config
    stream += be32(0x2000_0000) + be32(42) + be32(2) + [9, 9]              // keyframe pts=42
    stream += be32(0) + be32(7) + be32(0)                                  // paket kosong

    var p = VideoStreamParser()
    var events: [VideoEvent] = []
    for byte in stream { events += p.feed(Data([byte])) }  // datang satu per satu byte
    cek(events == [
        .deviceName("POCO M6 Pro"), .codec(VideoCodecID.h264), .session(width: 1080, height: 2400),
        .packet(config: true, keyFrame: false, pts: 0, data: Data([1, 2, 3])),
        .packet(config: false, keyFrame: true, pts: 42, data: Data([9, 9])),
        .packet(config: false, keyFrame: false, pts: 7, data: Data()),
    ], "video: nama, codec, session, paket")

    var q = VideoStreamParser()
    cek(q.feed(Data(stream)).count == 6, "video: semua datang sekaligus")
    cek(VideoCodecID.name(VideoCodecID.h264) == "H.264", "video: nama codec")
    cek(friendlyServerError("java.lang.SecurityException: ... INJECT_EVENTS permission") != nil, "pesan ramah INJECT_EVENTS")
    cek(friendlyServerError("[server] ERROR: Make sure you have enabled \"USB debugging (Security Settings)\" and then rebooted your device.")
        == friendlyServerError("INJECT_EVENTS"), "baris error kedua tidak menimpa pesan ramah")
    cek(friendlyServerError("[server] INFO: Device: POCO") == nil, "log INFO tidak ditampilkan")
}

// --- socket audio scrcpy: tanpa nama perangkat ---
do {
    var a = VideoStreamParser(deviceName: false)
    let bytes: [UInt8] = [0, 0x61, 0x61, 0x63] + [0x40, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2, 0x11, 0x90]
    cek(a.feed(Data(bytes)) == [.codec(VideoCodecID.aac), .packet(config: true, keyFrame: false, pts: 0, data: Data([0x11, 0x90]))],
        "audio: codec AAC + paket config")
    var off = VideoStreamParser(deviceName: false)
    cek(off.feed(Data([0, 0, 0, 0])) == [.codec(VideoCodecID.disabled)], "audio: HP tidak mendukung suara")
    // Byte ini sudah dicek diterima AudioQueue (status 0) di macOS.
    cek(aacMagicCookie(Data([0x11, 0x90])) == Data([0x03, 0x19, 0, 0, 0, 0x04, 0x11, 0x40, 0x15] + Array(repeating: 0, count: 11)
        + [0x05, 0x02, 0x11, 0x90, 0x06, 0x01, 0x02]), "audio: magic cookie ESDS")
}

// --- Annex-B → AVCC ---
do {
    let annexB = Data([0, 0, 0, 1, 0x67, 1, 2, 0, 0, 1, 0x68, 3, 0, 0, 0, 1, 0x65, 4, 5, 6])
    let units = annexBUnits(annexB)
    cek(units == [Data([0x67, 1, 2]), Data([0x68, 3]), Data([0x65, 4, 5, 6])], "annex-b: pisah SPS, PPS, frame")
    cek(avcc([Data([0x65, 4, 5])]) == Data([0, 0, 0, 3, 0x65, 4, 5]), "avcc: awalan panjang 4 byte")
    cek(annexBUnits(Data()).isEmpty, "annex-b: data kosong")
}

// --- socket control scrcpy (byte dibandingkan dengan control_msg.c v5.0.1) ---
do {
    let down = ControlMessage.touch(action: ControlMessage.actionDown, x: 100, y: 200, width: 864, height: 1920)
    cek(down == Data([2, 0, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xfe,   // type, action, pointer -2
                      0, 0, 0, 100, 0, 0, 0, 200, 0x03, 0x60, 0x07, 0x80,      // x, y, w, h
                      0xff, 0xff, 0, 0, 0, 0, 0, 0, 0, 0]), "control: touch down 32 byte")
    let up = ControlMessage.touch(action: ControlMessage.actionUp, x: 1, y: 2, width: 3, height: 4)
    cek(up.count == 32 && up[1] == 1 && up[22] == 0 && up[23] == 0, "control: touch up, tekanan 0")

    let s = ControlMessage.scroll(x: 5, y: 6, width: 864, height: 1920, h: -16, v: 2)
    cek(s.count == 21 && s[0] == 3, "control: scroll 21 byte")
    cek(s[13] == 0x80 && s[14] == 0x00 && s[15] == 0x10 && s[16] == 0x00, "control: scroll -16 → 0x8000, 2 → 0x1000")
    let max = ControlMessage.scroll(x: 0, y: 0, width: 1, height: 1, h: 99, v: 0)
    cek(max[13] == 0x7f && max[14] == 0xff, "control: scroll dibatasi 0x7fff")

    cek(ControlMessage.backOrScreenOn(action: 1) == Data([4, 1]), "control: Back")
    cek(ControlMessage.keycode(action: 0, ControlMessage.keycodeHome) == Data([0, 0, 0, 0, 0, 3] + Array(repeating: 0, count: 8)), "control: Home 14 byte")
    cek(ControlMessage.text("Hai é") == Data([1, 0, 0, 0, 6]) + Data("Hai é".utf8), "control: teks UTF-8 dengan panjang")
    cek(ControlMessage.text(String(repeating: "é", count: 200)).count == 1 + 4 + 300, "control: teks dipotong 300 byte utuh")
    cek(ControlMessage.keycode(action: 0, 67, repeat: 1)[9] == 1, "control: keycode repeat")
    cek(ControlMessage.displayPower(on: false) == Data([10, 0]), "control: layar mati")
    cek(ControlMessage.androidKeycode(macKeyCode: 36) == 66 && ControlMessage.androidKeycode(macKeyCode: 0) == nil, "keyboard: Enter → 66, huruf a bukan keycode")
}

// --- clipboard ---
do {
    cek(ControlMessage.setClipboard("hé") == Data([9, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 3]) + Data("hé".utf8), "clipboard: set ke HP")
    var p = DeviceMessageParser()
    let msg = Data([1, 0, 0, 0, 0, 0, 0, 0, 7]) + Data([2, 0, 1, 0, 2, 9, 9]) + Data([0, 0, 0, 0, 4]) + Data("Halo".utf8)
    var texts: [String] = []
    for byte in msg { texts += p.feed(Data([byte])) }  // datang satu per satu byte
    cek(texts == ["Halo"], "clipboard: teks dari HP, ack & UHID dilewati")
    cek(p.feed(Data([0, 0, 0, 0, 0, 0, 0, 0, 0, 2]) + Data("é".utf8)) == ["", "é"], "clipboard: teks kosong & UTF-8")
}

// --- wireless ---
do {
    let route = "10.0.0.0/8 dev ccmni1 proto kernel scope link src 10.29.202.248 \n192.168.1.0/24 dev wlan0 proto kernel scope link src 192.168.1.9\n"
    cek(wifiAddress(fromIPRoute: route) == "192.168.1.9", "wireless: IP Wi-Fi, bukan data seluler")
    cek(wifiAddress(fromIPRoute: "10.0.0.0/8 dev ccmni1 proto kernel scope link src 10.2.3.4\n") == nil, "wireless: tanpa Wi-Fi")
    let mdns = "List of discovered mdns services\nadb-abc-1\t_adb-tls-connect._tcp\t192.168.1.90:41000\nadb-abc-2\t_adb-tls-pairing._tcp\t192.168.1.9:37555\nadb-abc-1\t_adb-tls-connect._tcp\t192.168.1.9:40111\n"
    cek(mdnsAddress(fromServices: mdns, type: "_adb-tls-connect._tcp", ip: "192.168.1.9") == "192.168.1.9:40111", "wireless debugging: alamat HP kita, bukan .90")
    cek(mdnsAddress(fromServices: mdns, type: "_adb-tls-pairing._tcp") == "192.168.1.9:37555", "wireless debugging: port penyandingan")
    cek(mdnsAddress(fromServices: mdns, type: "_adb-tls-pairing._tcp", name: "keconnect-ABC") == nil
        && mdnsAddress(fromServices: mdns, type: "_adb-tls-pairing._tcp", name: "adb-abc-2") == "192.168.1.9:37555", "wireless debugging: QR cocok nama")
    cek(adbTLSAddress(fromServices: mdns, serial: "abc") == "192.168.1.90:41000" && adbTLSAddress(fromServices: mdns, serial: "xyz") == nil,
        "wireless: cari HP lewat nomor seri, bukan IP")
    let kenal = ["abc123": "192.168.1.9"]
    cek(phoneID(adbSerial: "abc123", known: kenal) == "abc123", "HP saya: USB")
    cek(phoneID(adbSerial: "192.168.1.9:5555", known: kenal) == "abc123", "HP saya: Wi-Fi 5555")
    cek(phoneID(adbSerial: "adb-abc123-Xy9zQ1._adb-tls-connect._tcp", known: [:]) == "abc123", "HP saya: Wireless debugging")
    cek(phoneID(adbSerial: "10.0.0.5:5555", known: kenal) == "10.0.0.5:5555", "HP saya: tidak dikenal")
    cek(mdnsAddress(fromServices: "List of discovered mdns services\n", type: "_adb-tls-pairing._tcp") == nil, "wireless debugging: belum ada")
}

// --- baterai ---
do {
    let dump = "Current Battery Service state:\n  AC powered: false\n  status: 3\n  health: 2\n  level: 88\n  scale: 100\n"
    cek(BatteryInfo.parse(dump) == BatteryInfo(level: 88, charging: false), "baterai: 88%, tidak mengisi")
    cek(BatteryInfo.parse("  status: 2\n  level: 5\n") == BatteryInfo(level: 5, charging: true), "baterai: sedang mengisi")
    cek(BatteryInfo.parse("error: closed") == nil, "baterai: output rusak")
}

// --- kirim file ---
do {
    cek(shellQuote("Foto liburan.jpg") == "'Foto liburan.jpg'", "kirim file: spasi")
    cek(shellQuote("a'b;$(rm x)") == "'a'\\''b;$(rm x)'", "kirim file: kutip & perintah tidak dijalankan")
    cek(installError("Performing Streamed Install\nSuccess\n") == nil, "instal: berhasil")
    cek(installError("adb: failed to install x.apk: Failure [INSTALL_FAILED_USER_RESTRICTED: Install canceled by user]")?.contains("Instal via USB") == true, "instal: Xiaomi menolak")
}

// --- aplikasi pendamping ---
do {
    let tokens = ["HP1": "rahasia-1", "HP2": "rahasia-2"]
    cek(companionAuth(hello: Data(#"{"type":"hello","id":1,"token":"rahasia-2"}"#.utf8), tokens: tokens) == "HP2", "pendamping: token benar diterima")
    cek(companionAuth(hello: Data(#"{"type":"hello","id":1}"#.utf8), tokens: tokens) == nil, "pendamping: tanpa token ditolak")
    cek(companionAuth(hello: Data(#"{"type":"hello","id":1,"token":"rahasia-3"}"#.utf8), tokens: tokens) == nil, "pendamping: token salah ditolak")
    cek(companionAuth(hello: Data(#"{"type":"hello","id":1,"token":""}"#.utf8), tokens: ["X": ""]) == nil, "pendamping: token kosong ditolak")
    cek(companionAuth(hello: Data(#"{"type":"ping","token":"rahasia-1"}"#.utf8), tokens: tokens) == nil, "pendamping: bukan hello ditolak")
    cek(companionAuth(hello: Data("bukan json".utf8), tokens: tokens) == nil, "pendamping: sampah ditolak")
    cek(installedVersionCode(fromDumpsys: "  Packages:\n    versionCode=12 minSdk=26 targetSdk=36\n") == 12, "pendamping: versi terpasang")
    cek(installedVersionCode(fromDumpsys: "Unable to find package: com.keconnect.android") == nil, "pendamping: belum terpasang")
}

// --- kirim ke Mac ---
do {
    cek(safeFileName("IMG_001.jpg") == "IMG_001.jpg", "terima file: nama biasa")
    cek(safeFileName("../../.ssh/authorized_keys") == "authorized_keys", "terima file: tanpa folder")
    cek(safeFileName("..") == "file" && safeFileName("") == "file" && safeFileName(".bashrc") == "bashrc", "terima file: nama kosong/tersembunyi")
    cek(singleWebURL(" https://example.com/a?b=1 \n")?.host == "example.com", "link: dibuka di browser")
    cek(singleWebURL("lihat https://example.com") == nil, "link: teks campuran jadi teks")
    cek(singleWebURL("javascript:alert(1)") == nil && singleWebURL("file:///etc/passwd") == nil, "link: hanya http(s)")
}

exit(gagal == 0 ? 0 : 1)
