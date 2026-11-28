package com.keconnect.android

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import android.util.Base64
import org.json.JSONObject
import java.util.UUID
import kotlin.concurrent.thread

/** Kirim file/teks dari menu Share HP ke Mac. File dipotong 64 KB, progres di notifikasi HP. */
object ShareSender {
    const val ACTION = "com.keconnect.android.SHARE"
    private const val CHANNEL = "transfer"
    private const val NOTIFICATION_ID = 2

    fun send(context: Context, intent: Intent) {
        val uris = (0 until (intent.clipData?.itemCount ?: 0)).mapNotNull { intent.clipData?.getItemAt(it)?.uri }
        val text = intent.getStringExtra(Intent.EXTRA_TEXT)
        thread(name = "keconnect-share") {
            if (uris.isEmpty()) {
                if (text != null) ConnectionService.sendBlocking(JSONObject().put("type", "share.text").put("text", text))
            } else {
                try {
                    sendFiles(context, uris)
                } catch (_: Exception) {
                    // Izin baca dicabut atau file hilang di tengah jalan: jangan sampai aplikasi tertutup paksa.
                    progress(context, "Gagal mengirim ke Mac. File tidak bisa dibaca.", null)
                }
            }
        }
    }

    // shortcut: potongan dikirim sebagai base64 di JSON (+33% ukuran) agar format per baris tetap satu; ganti ke bingkai biner bila terlalu lambat.
    private fun sendFiles(context: Context, uris: List<Uri>) {
        val files = uris.map { meta(context, it) }
        val total = files.sumOf { it.second }.coerceAtLeast(1)
        val batch = UUID.randomUUID().toString()
        var sent = 0L
        var lastPercent = -1
        val ok = files.withIndex().all { (index, file) ->
            val (name, size) = file
            val id = "$batch-$index"
            ConnectionService.sendBlocking(JSONObject().put("type", "share.file.begin").put("transfer", id)
                .put("name", name).put("size", size).put("index", index).put("count", files.size)) &&
                (context.contentResolver.openInputStream(uris[index])?.use { input ->
                    val buffer = ByteArray(64 * 1024)
                    while (true) {
                        val n = input.read(buffer)
                        if (n < 0) break
                        if (!ConnectionService.sendBlocking(JSONObject().put("type", "share.file.chunk").put("transfer", id)
                                .put("data", Base64.encodeToString(buffer, 0, n, Base64.NO_WRAP)))) return@use false
                        sent += n
                        val percent = (sent * 100 / total).toInt()
                        if (percent != lastPercent) {
                            lastPercent = percent
                            progress(context, "Mengirim ke Mac (${index + 1}/${files.size})", percent)
                        }
                    }
                    true
                } ?: false) &&
                ConnectionService.sendBlocking(JSONObject().put("type", "share.file.end").put("transfer", id))
        }
        progress(context, if (ok) "Terkirim ke Mac" else "Gagal mengirim ke Mac. Pastikan HP tersambung.", null)
    }

    private fun meta(context: Context, uri: Uri): Pair<String, Long> {
        context.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE), null, null, null)?.use {
            if (it.moveToFirst()) {
                return Pair(it.getString(0) ?: "file", if (it.isNull(1)) 0L else it.getLong(1))
            }
        }
        return Pair(uri.lastPathSegment ?: "file", 0L)
    }

    /** percent null = selesai (notifikasi biasa yang bisa dihapus). */
    private fun progress(context: Context, title: String, percent: Int?) {
        val manager = context.getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(NotificationChannel(CHANNEL, "Kirim ke Mac", NotificationManager.IMPORTANCE_LOW))
        val builder = Notification.Builder(context, CHANNEL).setSmallIcon(R.drawable.ic_phone).setContentTitle(title)
        if (percent != null) builder.setProgress(100, percent, false).setOngoing(true)
        manager.notify(NOTIFICATION_ID, builder.build())
    }
}
