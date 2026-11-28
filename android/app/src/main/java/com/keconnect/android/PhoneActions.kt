package com.keconnect.android

import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.Ringtone
import android.media.RingtoneManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.telecom.TelecomManager
import org.json.JSONObject

/** Perintah Mac yang dijalankan di HP: bunyikan HP, angkat/tolak panggilan. */
object PhoneActions {
    const val ACTION_STOP_RING = "com.keconnect.android.STOP_RING"
    private const val CHANNEL = "ring"
    private const val NOTIFICATION_ID = 3
    private val main = Handler(Looper.getMainLooper())
    private var ringtone: Ringtone? = null
    private var savedVolume = -1

    fun handle(context: Context, message: JSONObject) {
        main.post {
            when (message.optString("type")) {
                "ring.start" -> startRing(context)
                "ring.stop" -> stopRing(context)
                "call.answer" -> call(context, answer = true)
                "call.decline" -> call(context, answer = false)
            }
        }
    }

    /** Bunyi alarm, volume penuh: tetap terdengar walau HP dalam mode senyap. Berhenti sendiri setelah 30 detik. */
    private fun startRing(context: Context) {
        if (ringtone != null) return
        val uri = RingtoneManager.getActualDefaultRingtoneUri(context, RingtoneManager.TYPE_ALARM)
            ?: RingtoneManager.getActualDefaultRingtoneUri(context, RingtoneManager.TYPE_RINGTONE) ?: return
        val tone = RingtoneManager.getRingtone(context, uri) ?: return
        tone.audioAttributes = AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).build()
        if (Build.VERSION.SDK_INT >= 28) tone.isLooping = true
        val audio = context.getSystemService(AudioManager::class.java)
        savedVolume = audio.getStreamVolume(AudioManager.STREAM_ALARM)
        audio.setStreamVolume(AudioManager.STREAM_ALARM, audio.getStreamMaxVolume(AudioManager.STREAM_ALARM), 0)
        tone.play()
        ringtone = tone
        main.postDelayed({ stopRing(context) }, 30_000)

        val manager = context.getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(NotificationChannel(CHANNEL, "Bunyikan HP", NotificationManager.IMPORTANCE_HIGH))
        val stop = PendingIntent.getService(context, 0,
            Intent(context, ConnectionService::class.java).setAction(ACTION_STOP_RING), PendingIntent.FLAG_IMMUTABLE)
        manager.notify(NOTIFICATION_ID, Notification.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_phone)
            .setContentTitle("HP dibunyikan dari Mac")
            .setContentText("Ketuk untuk menghentikan")
            .setContentIntent(stop)
            .addAction(Notification.Action.Builder(null, "Hentikan", stop).build())
            .setOngoing(true)
            .build())
    }

    fun stopRing(context: Context) {
        val tone = ringtone ?: return
        ringtone = null
        tone.stop()
        main.removeCallbacksAndMessages(null)
        if (savedVolume >= 0) context.getSystemService(AudioManager::class.java)
            .setStreamVolume(AudioManager.STREAM_ALARM, savedVolume, 0)
        context.getSystemService(NotificationManager::class.java).cancel(NOTIFICATION_ID)
        ConnectionService.send(JSONObject().put("type", "ring.stopped"))
    }

    @SuppressLint("MissingPermission")  // ANSWER_PHONE_CALLS diberikan Mac lewat adb atau dari layar Keconnect
    private fun call(context: Context, answer: Boolean) {
        val telecom = context.getSystemService(TelecomManager::class.java)
        try {
            @Suppress("DEPRECATION")
            if (answer) telecom.acceptRingingCall() else if (Build.VERSION.SDK_INT >= 28) telecom.endCall()
        } catch (_: SecurityException) {
            // Izin panggilan belum diberikan.
        }
    }
}
