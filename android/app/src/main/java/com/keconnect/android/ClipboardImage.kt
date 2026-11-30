package com.keconnect.android

import android.content.ClipData
import android.content.ClipboardManager
import android.content.ContentUris
import android.content.Context
import android.database.ContentObserver
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.util.Base64
import androidx.core.content.FileProvider
import org.json.JSONObject
import java.io.File

/**
 * Clipboard gambar (Part 20b).
 * Mac → HP: `clipboard.image` disimpan di cache lalu dipasang sebagai clipboard (URI FileProvider).
 * HP → Mac: Android melarang membaca clipboard di latar, jadi screenshot baru di HP yang dikirim ke clipboard Mac.
 */
object ClipboardImage {
    private const val MAX_BYTES = 5 shl 20  // jalur ke Mac membatasi 8 MB per pesan (base64 +33%)
    private val main = Handler(Looper.getMainLooper())
    private var observer: ContentObserver? = null
    private var lastSent = -1L

    fun set(context: Context, message: JSONObject) {
        val bytes = try {
            Base64.decode(message.optString("data"), Base64.DEFAULT)
        } catch (_: IllegalArgumentException) {
            return
        }
        val dir = File(context.cacheDir, "clipboard").apply { mkdirs() }
        dir.listFiles()?.forEach { it.delete() }  // satu gambar saja; nama baru agar aplikasi tidak memakai salinan lama
        val png = bytes.size > 4 && bytes[1] == 'P'.code.toByte()
        val file = File(dir, "mac-${System.currentTimeMillis()}.${if (png) "png" else "jpg"}").apply { writeBytes(bytes) }
        val uri = FileProvider.getUriForFile(context, "${context.packageName}.files", file)
        main.post {
            val clipboard = context.getSystemService(ClipboardManager::class.java)
            clipboard.setPrimaryClip(ClipData.newUri(context.contentResolver, "Gambar dari Mac", uri))
        }
    }

    /** Pantau screenshot baru selama layanan sambungan hidup. */
    fun watch(context: Context) {
        if (observer != null) return
        val resolver = context.contentResolver
        observer = object : ContentObserver(main) {
            override fun onChange(selfChange: Boolean, uri: Uri?) {
                Thread { latestScreenshot(context)?.let(::sendToMac) }.start()
            }
        }.also { resolver.registerContentObserver(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, true, it) }
    }

    fun unwatch(context: Context) {
        observer?.let { context.contentResolver.unregisterContentObserver(it) }
        observer = null
    }

    /** Screenshot yang selesai ditulis dalam 15 detik terakhir dan belum dikirim. Tanpa izin baca foto: null. */
    @Synchronized
    private fun latestScreenshot(context: Context): ByteArray? {
        val column = if (Build.VERSION.SDK_INT >= 29) MediaStore.Images.Media.RELATIVE_PATH else MediaStore.Images.Media.DATA
        var where = "$column LIKE ? AND ${MediaStore.Images.Media.DATE_ADDED} > ?"
        if (Build.VERSION.SDK_INT >= 29) where += " AND ${MediaStore.Images.Media.IS_PENDING} = 0"
        val args = arrayOf("%Screenshots%", (System.currentTimeMillis() / 1000 - 15).toString())
        val cursor = try {
            context.contentResolver.query(
                MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
                arrayOf(MediaStore.Images.Media._ID, MediaStore.Images.Media.SIZE),
                where, args, "${MediaStore.Images.Media.DATE_ADDED} DESC"
            )
        } catch (_: SecurityException) {
            null
        } ?: return null
        cursor.use {
            if (!it.moveToFirst()) return null
            val id = it.getLong(0)
            if (id == lastSent || it.getLong(1) > MAX_BYTES) return null
            lastSent = id
            val uri = ContentUris.withAppendedId(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, id)
            return context.contentResolver.openInputStream(uri)?.use { s -> s.readBytes() }
        }
    }

    private fun sendToMac(bytes: ByteArray) {
        ConnectionService.send(JSONObject().put("type", "clipboard.image").put("data", Base64.encodeToString(bytes, Base64.NO_WRAP)))
    }
}
