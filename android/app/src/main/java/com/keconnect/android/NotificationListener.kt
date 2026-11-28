package com.keconnect.android

import android.app.Notification
import android.app.PendingIntent
import android.app.RemoteInput
import android.content.Intent
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.telephony.TelephonyManager
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.util.Base64
import androidx.core.graphics.drawable.toBitmap
import org.json.JSONArray
import org.json.JSONObject
import java.io.ByteArrayOutputStream

/** Meneruskan notifikasi HP ke Mac (`notification.posted` / `notification.removed`). */
class NotificationListener : NotificationListenerService() {
    companion object {
        @Volatile private var instance: NotificationListener? = null
        private val main = Handler(Looper.getMainLooper())

        /** Perintah dari Mac (dipanggil dari thread sambungan): balas, jalankan aksi, atau hapus. */
        fun handle(message: JSONObject) {
            main.post { instance?.command(message) }
        }
    }

    /** key → notifikasi terakhir, untuk menjalankan aksinya saat Mac meminta. */
    private val active = HashMap<String, Notification>()

    override fun onListenerConnected() {
        instance = this
    }

    override fun onListenerDisconnected() {
        if (instance == this) instance = null
    }

    /** key → isi terakhir yang dikirim. Notifikasi yang diperbarui tanpa isi baru tidak dikirim ulang. */
    private val sent = HashMap<String, String>()
    private val icons = HashMap<String, String>()

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        val n = sbn.notification
        if (n.category == Notification.CATEGORY_CALL) return call(sbn)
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
        active[sbn.key] = n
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
            .put("icon", icon(sbn.packageName))
            .put("actions", actions(n)))
    }

    /** Tombol notifikasi: index, judul, dan apakah bisa diisi teks (Balas). Maks 3, seperti tampilan Android. */
    private fun actions(n: Notification): JSONArray {
        val list = JSONArray()
        n.actions?.take(3)?.forEachIndexed { index, action ->
            val title = action.title?.toString() ?: return@forEachIndexed
            list.put(JSONObject()
                .put("index", index)
                .put("title", title)
                .put("reply", action.remoteInputs?.any { it.allowFreeFormInput } == true))
        }
        return list
    }

    private fun command(message: JSONObject) {
        val key = message.optString("key")
        when (message.optString("type")) {
            "notification.dismiss" -> cancelNotification(key)
            "notification.action", "notification.reply" -> {
                val action = active[key]?.actions?.getOrNull(message.optInt("index", -1)) ?: return
                try {
                    if (message.optString("type") == "notification.reply") {
                        val inputs = action.remoteInputs ?: return
                        val results = Bundle().apply { inputs.forEach { putCharSequence(it.resultKey, message.optString("text")) } }
                        val intent = Intent()
                        RemoteInput.addResultsToIntent(inputs, intent, results)
                        action.actionIntent.send(this, 0, intent)
                    } else {
                        action.actionIntent.send()
                    }
                } catch (_: PendingIntent.CanceledException) {
                    // Notifikasi sudah kedaluwarsa (mis. pesan sudah dibaca di HP).
                }
            }
        }
    }

    /** key notifikasi panggilan yang sedang berdering (sudah dikabarkan ke Mac). */
    private val ringing = HashSet<String>()

    /** Notifikasi dialer: berdering → `call.incoming` (nama/nomor dari judulnya); diangkat/selesai → `call.ended`. */
    private fun call(sbn: StatusBarNotification) {
        val isRinging = try {
            @Suppress("DEPRECATION")
            getSystemService(TelephonyManager::class.java).callState == TelephonyManager.CALL_STATE_RINGING
        } catch (_: SecurityException) {
            false  // izin status telepon belum ada
        }
        if (isRinging && ringing.add(sbn.key)) {
            val caller = sbn.notification.extras.getCharSequence(Notification.EXTRA_TITLE)?.toString().orEmpty()
            ConnectionService.send(JSONObject().put("type", "call.incoming").put("key", sbn.key).put("caller", caller))
        } else if (!isRinging && ringing.remove(sbn.key)) {
            ConnectionService.send(JSONObject().put("type", "call.ended").put("key", sbn.key))
        }
    }

    override fun onNotificationRemoved(sbn: StatusBarNotification) {
        if (ringing.remove(sbn.key)) ConnectionService.send(JSONObject().put("type", "call.ended").put("key", sbn.key))
        active.remove(sbn.key)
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
