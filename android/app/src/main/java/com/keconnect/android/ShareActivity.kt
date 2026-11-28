package com.keconnect.android

import android.app.Activity
import android.content.ClipData
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.widget.Toast
import androidx.core.content.IntentCompat

/** Target menu Share "Kirim ke Mac". Tanpa tampilan: serahkan ke layanan sambungan lalu tutup. */
class ShareActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (!ConnectionService.connected) {
            Toast.makeText(this, "Mac tidak tersambung", Toast.LENGTH_SHORT).show()
            finish()
            return
        }
        val uris = when (intent.action) {
            Intent.ACTION_SEND_MULTIPLE -> IntentCompat.getParcelableArrayListExtra(intent, Intent.EXTRA_STREAM, Uri::class.java).orEmpty()
            else -> listOfNotNull(IntentCompat.getParcelableExtra(intent, Intent.EXTRA_STREAM, Uri::class.java))
        }
        val forward = Intent(this, ConnectionService::class.java).setAction(ShareSender.ACTION)
        if (uris.isNotEmpty()) {
            // Teruskan izin baca file ke layanan; izin dari Activity ini hilang begitu ditutup.
            val clip = ClipData.newRawUri("file", uris[0])
            uris.drop(1).forEach { clip.addItem(ClipData.Item(it)) }
            forward.clipData = clip
            forward.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        } else {
            forward.putExtra(Intent.EXTRA_TEXT, intent.getStringExtra(Intent.EXTRA_TEXT) ?: run { finish(); return })
        }
        val message = try {
            startForegroundService(forward)
            if (uris.isEmpty()) "Dikirim ke Mac" else "Mengirim ${uris.size} file ke Mac"
        } catch (_: SecurityException) {
            "File ini tidak bisa dibaca Keconnect"  // aplikasi pengirim tidak memberi izin baca
        }
        Toast.makeText(this, message, Toast.LENGTH_SHORT).show()
        finish()
    }
}
