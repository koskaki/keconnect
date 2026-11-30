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
import java.io.BufferedReader
import java.io.BufferedWriter
import java.io.IOException
import java.net.InetSocketAddress
import java.net.Socket
import java.net.SocketTimeoutException
import java.util.concurrent.Executors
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

        /** Keadaan sakelar di Mac (`mac.state`), null bila belum tersambung. */
        var macState by mutableStateOf<JSONObject?>(null)
            private set

        /** Ubah sakelar di Mac. Layar langsung ikut berubah; Mac mengirim keadaan sebenarnya sesudahnya. */
        fun setOnMac(key: String, value: Any) {
            macState = JSONObject(macState?.toString() ?: "{}").put(key, value)
            send(JSONObject().put("type", "mac.set").put("key", key).put("value", value))
        }

        /** Nama Mac yang tersambung (dari `hello.ok`). */
        var macName by mutableStateOf<String?>(null)
            private set
        /** Diputus dari HP: tidak menyambung ke Mac sampai "Sambungkan lagi" (di HP atau Mac). */
        var paused by mutableStateOf(false)
            private set
        @Volatile private var socket: Socket? = null
        @Volatile private var instance: ConnectionService? = null

        fun loadPaused(context: Context) {
            paused = context.getSharedPreferences("keconnect", MODE_PRIVATE).getBoolean("paused", false)
        }

        private fun savePaused(context: Context, value: Boolean) {
            paused = value
            context.getSharedPreferences("keconnect", MODE_PRIVATE).edit().putBoolean("paused", value).apply()
        }

        /** Putuskan dari HP: beri tahu Mac (berhenti memakai HP ini), lalu tutup sambungan. */
        fun pause(context: Context) {
            savePaused(context, true)
            sender.execute {
                writer?.let { write(it, JSONObject().put("type", "phone.pause")) }
                try { socket?.close() } catch (_: IOException) {}
            }
            instance?.showNotification()
        }

        fun resume(context: Context) {
            savePaused(context, false)
            start(context)  // membangunkan thread sambungan
        }

        @Volatile private var writer: BufferedWriter? = null
        private val ids = AtomicInteger()
        // Satu thread pengirim: pemanggil (mis. NotificationListener) jalan di main thread, jaringan tidak boleh di sana.
        private val sender = Executors.newSingleThreadExecutor()

        /** Kirim pesan ke Mac bila tersambung; bila tidak, pesan dibuang. */
        fun send(message: JSONObject) {
            sender.execute { writer?.let { write(it, message) } }
        }

        /** Kirim langsung dari thread pemanggil (jangan dari main thread). false = tidak tersambung atau putus. */
        fun sendBlocking(message: JSONObject): Boolean {
            val out = writer ?: return false
            return write(out, message) && writer === out
        }

        private fun write(out: BufferedWriter, message: JSONObject): Boolean = try {
            synchronized(out) {
                out.write(message.put("id", ids.incrementAndGet()).toString())
                out.write("\n")
                out.flush()
            }
            true
        } catch (_: IOException) {
            false  // sambungan putus: thread sambungan akan menyadarinya dan menyambung ulang
        }

        fun token(context: Context): String? =
            context.getSharedPreferences("keconnect", MODE_PRIVATE).getString("token", null)

        fun start(context: Context) {
            if (token(context) != null) context.startForegroundService(Intent(context, ConnectionService::class.java))
        }
    }

    private var worker: Thread? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        instance = this
        loadPaused(this)
        ClipboardImage.watch(this)
        intent?.getStringExtra("token")?.let {
            getSharedPreferences("keconnect", MODE_PRIVATE).edit().putString("token", it).apply()
            savePaused(this, false)  // dijalankan Mac = Mac memilih "Sambungkan lagi"
        }
        showNotification()
        if (intent?.action == PhoneActions.ACTION_STOP_RING) {
            PhoneActions.stopRing(this)
            return START_STICKY
        }
        if (intent?.action == ShareSender.ACTION) {
            ShareSender.send(this, intent)  // izin baca file ikut intent ini selama layanan hidup
            return START_STICKY
        }
        val running = worker
        if (running == null) {
            worker = Thread(::loop, "keconnect-connection").also { it.start() }
        } else {
            running.interrupt()  // Mac baru tersambung: hentikan jeda tunggu, coba sekarang
        }
        return START_STICKY
    }

    override fun onDestroy() {
        instance = null
        ClipboardImage.unwatch(this)
        worker?.let { worker = null; it.interrupt() }
        setConnected(false)
    }

    private fun loop() {
        var delay = 1000L
        while (worker == Thread.currentThread()) {
            try {
                if (!paused) session()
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
            ConnectionService.socket = socket
            socket.connect(InetSocketAddress("127.0.0.1", PORT), 3000)
            socket.tcpNoDelay = true
            // Mac mengirim ping tiap 20 detik; diam 60 detik = sambungan mati.
            socket.soTimeout = 60_000
            val out = socket.getOutputStream().bufferedWriter()
            val input = socket.getInputStream().bufferedReader()
            write(out, JSONObject()
                .put("type", "hello")
                .put("token", token)
                .put("model", "${Build.MANUFACTURER} ${Build.MODEL}")
                .put("android", Build.VERSION.RELEASE)
                .put("version", packageManager.getPackageInfo(packageName, 0).versionName))
            val reply = JSONObject(input.readLine() ?: throw IOException("ditolak Mac"))
            if (reply.optString("type") != "hello.ok") throw IOException("ditolak Mac")
            macName = reply.optString("mac").ifEmpty { "Mac" }
            writer = out
            setConnected(true)
            sender.execute {
                writer?.let { write(it, PhoneInfo.apps(this)) }
                PhoneInfo.notificationSound(this)?.let { sound -> writer?.let { write(it, sound) } }
            }
            try {
                readLoop(input)
            } finally {
                writer = null
            }
        }
    }

    private fun readLoop(input: BufferedReader) {
        while (true) {
            val line = try {
                input.readLine()
            } catch (e: SocketTimeoutException) {
                throw IOException("Mac diam", e)
            } ?: return
            val message = JSONObject(line)
            val type = message.optString("type")
            if (type == "mac.state") macState = message
            if (type == "clipboard.image") ClipboardImage.set(this, message)
            if (type.startsWith("notification.")) NotificationListener.handle(message)
            if (type.startsWith("ring.") || type.startsWith("call.")) PhoneActions.handle(this, message)
        }
    }

    private fun setConnected(value: Boolean) {
        if (!value) macState = null
        if (connected == value) return
        connected = value
        showNotification()
    }

    fun showNotification() {
        val manager = getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL, "Sambungan ke Mac", NotificationManager.IMPORTANCE_LOW)
        )
        val open = PendingIntent.getActivity(
            this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE
        )
        val notification = Notification.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_phone)
            .setContentTitle(when {
                connected -> "Tersambung ke ${macName ?: "Mac"}"
                paused -> "Diputus dari Mac"
                else -> "Menunggu Mac…"
            })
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
