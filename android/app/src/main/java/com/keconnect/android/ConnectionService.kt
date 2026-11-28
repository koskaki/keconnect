package com.keconnect.android

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import org.json.JSONObject
import java.io.BufferedWriter
import java.io.IOException
import java.net.InetSocketAddress
import java.net.Socket
import java.net.SocketTimeoutException
import java.util.concurrent.atomic.AtomicInteger

/**
 * Tetap tersambung ke Keconnect di Mac lewat `adb reverse` (127.0.0.1:27200 di HP → Mac).
 * Dijalankan Mac lewat adb dengan token rahasia; token disimpan agar bisa jalan sendiri setelah boot.
 */
class ConnectionService : Service() {
    companion object {
        const val PORT = 27200
        private const val CHANNEL = "connection"
        var connected by mutableStateOf(false)
            private set

        fun token(context: Context): String? =
            context.getSharedPreferences("keconnect", MODE_PRIVATE).getString("token", null)

        fun start(context: Context) {
            if (token(context) != null) context.startForegroundService(Intent(context, ConnectionService::class.java))
        }
    }

    private var worker: Thread? = null
    private val ids = AtomicInteger()

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        intent?.getStringExtra("token")?.let {
            getSharedPreferences("keconnect", MODE_PRIVATE).edit().putString("token", it).apply()
        }
        showNotification()
        val running = worker
        if (running == null) {
            worker = Thread(::loop, "keconnect-connection").also { it.start() }
        } else {
            running.interrupt()  // Mac baru tersambung: hentikan jeda tunggu, coba sekarang
        }
        return START_STICKY
    }

    override fun onDestroy() {
        worker?.let { worker = null; it.interrupt() }
        setConnected(false)
    }

    private fun loop() {
        var delay = 1000L
        while (worker == Thread.currentThread()) {
            try {
                session()
                delay = 1000L  // sempat tersambung: coba lagi cepat
            } catch (_: IOException) {
            } catch (_: org.json.JSONException) {
            }
            setConnected(false)
            try {
                Thread.sleep(delay)
            } catch (_: InterruptedException) {
                delay = 1000L
            }
            delay = (delay * 2).coerceAtMost(60_000L)
        }
    }

    private fun session() {
        val token = token(this) ?: throw IOException("belum ada token")
        Socket().use { socket ->
            socket.connect(InetSocketAddress("127.0.0.1", PORT), 3000)
            socket.tcpNoDelay = true
            // Mac mengirim ping tiap 20 detik; diam 60 detik = sambungan mati.
            socket.soTimeout = 60_000
            val out = socket.getOutputStream().bufferedWriter()
            val input = socket.getInputStream().bufferedReader()
            send(out, JSONObject()
                .put("type", "hello")
                .put("token", token)
                .put("model", "${Build.MANUFACTURER} ${Build.MODEL}")
                .put("android", Build.VERSION.RELEASE)
                .put("version", packageManager.getPackageInfo(packageName, 0).versionName))
            val reply = JSONObject(input.readLine() ?: throw IOException("ditolak Mac"))
            if (reply.optString("type") != "hello.ok") throw IOException("ditolak Mac")
            setConnected(true)
            while (true) {
                val line = try {
                    input.readLine()
                } catch (e: SocketTimeoutException) {
                    throw IOException("Mac diam", e)
                } ?: return
                // Part 14+: tangani pesan dari Mac di sini. Sekarang hanya "ping".
                if (JSONObject(line).optString("type") == "ping") continue
            }
        }
    }

    private fun send(out: BufferedWriter, message: JSONObject) {
        out.write(message.put("id", ids.incrementAndGet()).toString())
        out.write("\n")
        out.flush()
    }

    private fun setConnected(value: Boolean) {
        if (connected == value) return
        connected = value
        showNotification()
    }

    private fun showNotification() {
        val manager = getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL, "Sambungan ke Mac", NotificationManager.IMPORTANCE_LOW)
        )
        val open = PendingIntent.getActivity(
            this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE
        )
        val notification = Notification.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_phone)
            .setContentTitle(if (connected) "Tersambung ke Mac" else "Menunggu Mac…")
            .setContentIntent(open)
            .setOngoing(true)
            .build()
        if (Build.VERSION.SDK_INT >= 29) {
            startForeground(1, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE)
        } else {
            startForeground(1, notification)
        }
    }
}
