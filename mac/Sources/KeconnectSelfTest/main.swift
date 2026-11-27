// Pengecekan logika murni tanpa XCTest. Keluar dengan kode 1 bila ada yang gagal.
import Foundation

var gagal = 0
func cek(_ kondisi: Bool, _ nama: String) {
    print(kondisi ? "✅ \(nama)" : "❌ \(nama)")
    if !kondisi { gagal += 1 }
}

// Belum ada logika untuk dites (parser adb menyusul di Part 03).
cek(true, "self-test berjalan")

exit(gagal == 0 ? 0 : 1)
