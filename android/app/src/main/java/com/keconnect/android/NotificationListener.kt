package com.keconnect.android

import android.app.Notification
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.util.Base64
import androidx.core.graphics.drawable.toBitmap
import org.json.JSONObject
import java.io.ByteArrayOutputStream

/** Meneruskan notifikasi HP ke Mac (`notification.posted` / `notification.removed`). */
class NotificationListener : NotificationListenerService() {
    /** key → isi terakhir yang dikirim. Notifikasi yang diperbarui tanpa isi baru tidak dikirim ulang. */
    private val sent = HashMap<String, String>()
    private val icons = HashMap<String, String>()

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        val n = sbn.notification
        // Lewati: Keconnect sendiri, notifikasi berjalan (musik, download, layanan), ringkasan grup (isinya sudah dikirim per pesan).
        if (sbn.packageName == packageName || sbn.isOngoing ||
            n.flags and (Notification.FLAG_GROUP_SUMMARY or Notification.FLAG_FOREGROUND_SERVICE) != 0 ||
            n.extras.getInt(Notification.EXTRA_PROGRESS_MAX) > 0
        ) return
        val title = n.extras.getCharSequence(Notification.EXTRA_TITLE)?.toString().orEmpty()
        val text = (n.extras.getCharSequence(Notification.EXTRA_BIG_TEXT)
            ?: n.extras.getCharSequence(Notification.EXTRA_TEXT))?.toString().orEmpty().take(2000)
        if (title.isBlank() && text.isBlank()) return
        val content = "$title\n$text"
        if (sent[sbn.key] == content) return
        sent[sbn.key] = content
        val app = try {
            packageManager.getApplicationLabel(packageManager.getApplicationInfo(sbn.packageName, 0)).toString()
        } catch (_: Exception) {
            sbn.packageName
        }
        ConnectionService.send(JSONObject()
            .put("type", "notification.posted")
            .put("key", sbn.key)
            .put("package", sbn.packageName)
            .put("app", app)
            .put("title", title)
            .put("text", text)
            .put("icon", icon(sbn.packageName)))
    }

    override fun onNotificationRemoved(sbn: StatusBarNotification) {
        if (sent.remove(sbn.key) != null) {
            ConnectionService.send(JSONObject().put("type", "notification.removed").put("key", sbn.key))
        }
    }

    /** Ikon aplikasi 96 px, PNG base64. Disimpan per aplikasi. */
    private fun icon(pkg: String): String = icons.getOrPut(pkg) {
        try {
            val png = ByteArrayOutputStream()
            packageManager.getApplicationIcon(pkg).toBitmap(96, 96)
                .compress(android.graphics.Bitmap.CompressFormat.PNG, 100, png)
            Base64.encodeToString(png.toByteArray(), Base64.NO_WRAP)
        } catch (_: Exception) {
            ""
        }
    }
}
