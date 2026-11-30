package com.keconnect.android

import android.Manifest
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.provider.Settings
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.core.app.NotificationManagerCompat

private val Brand = Color(0xFF2F6FEB)
private val LightColors = lightColorScheme(
    primary = Brand, primaryContainer = Color(0xFFDCE6FF), onPrimaryContainer = Color(0xFF0B2A66),
    background = Color(0xFFF5F7FB), surface = Color(0xFFF5F7FB)
)
private val DarkColors = darkColorScheme(
    primary = Color(0xFFAFC6FF), primaryContainer = Color(0xFF1E3F8A), onPrimaryContainer = Color(0xFFDCE6FF)
)

class MainActivity : ComponentActivity() {
    private var refresh by mutableIntStateOf(0)  // naik saat kembali dari Pengaturan → cek izin ulang

    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        ConnectionService.loadPaused(this)
        ConnectionService.start(this)
        setContent {
            MaterialTheme(colorScheme = if (isSystemInDarkTheme()) DarkColors else LightColors) {
                Surface(color = MaterialTheme.colorScheme.background) { Screen() }
            }
        }
    }

    override fun onResume() {
        super.onResume()
        refresh++
    }

    @Composable
    private fun Screen() {
        refresh.let { }  // dibaca agar layar dihitung ulang
        Column(
            Modifier.fillMaxSize().verticalScroll(rememberScrollState()).safeDrawingPadding().padding(20.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp)
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.size(44.dp).clip(RoundedCornerShape(12.dp)).background(Brand), Alignment.Center) {
                    Image(painterResource(R.drawable.ic_phone), null, Modifier.size(26.dp))
                }
                Spacer(Modifier.width(12.dp))
                Column {
                    Text("Keconnect", style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.SemiBold)
                    Text("Pendamping untuk Mac", style = MaterialTheme.typography.bodyMedium,
                        color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
            StatusCard()
            ConnectionService.macState?.let { mac ->
                // Sakelar utama saja; setelan detail (kualitas, fps, resolusi kamera) tetap di Mac.
                Section("Kontrol Mac", null) {
                    MacSwitch("Tampilkan layar HP di Mac", "Jendela layar HP terbuka di Mac.", mac, "mirror")
                    MacSwitch("Suara HP di Mac", "Suara aplikasi HP keluar dari Mac saat layar HP tampil.", mac, "audio")
                    MacSwitch("Kamera HP untuk Mac", "Untuk Zoom/Meet lewat OBS.", mac, "camera")
                    Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(1f)) {
                            Text("Pakai kamera depan", style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.Medium)
                            Text("Mati = kamera belakang (lebih tajam).", style = MaterialTheme.typography.bodySmall,
                                color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                        Switch(mac.optString("cameraFacing") == "front",
                            { ConnectionService.setOnMac("cameraFacing", if (it) "front" else "back") },
                            Modifier.semantics { contentDescription = "Pakai kamera depan" })
                    }
                    MacSwitch("Clipboard bersama", "Salin di HP, tempel di Mac, dan sebaliknya.", mac, "clipboard")
                    MacSwitch("Notifikasi HP di Mac", "Notifikasi HP muncul di Mac.", mac, "notifications")
                }
            }

            val items = buildList {
                if (Build.VERSION.SDK_INT >= 33) add(Triple("Notifikasi Keconnect", "Status sambungan dan progres kirim file.", notificationsAllowed()) to {
                    requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1)
                })
                add(Triple("Akses notifikasi", "Teruskan notifikasi HP ke Mac, dan balas dari sana.", notificationAccess()) to {
                    startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
                })
                add(Triple("Telepon", "Angkat atau tolak panggilan dari Mac. Suara tetap di HP atau earphone.", callsAllowed()) to {
                    requestPermissions(arrayOf(Manifest.permission.READ_PHONE_STATE, Manifest.permission.ANSWER_PHONE_CALLS), 2)
                })
                add(Triple("Jalan di latar", "Agar tidak dimatikan penghemat baterai.", batteryExempt()) to {
                    startActivity(Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, Uri.parse("package:$packageName")))
                })
            }
            val active = items.count { it.first.third }
            Section("Izin", "$active dari ${items.size} aktif") {
                items.forEachIndexed { i, (info, enable) ->
                    if (i > 0) HorizontalDivider(Modifier.padding(horizontal = 16.dp))
                    Permission(info.first, info.second, info.third, enable)
                }
                if (Build.MANUFACTURER.equals("xiaomi", ignoreCase = true)) {
                    HorizontalDivider(Modifier.padding(horizontal = 16.dp))
                    // Status Autostart Xiaomi tidak bisa dibaca aplikasi; tombol selalu tampil.
                    Permission("Autostart", "Agar Keconnect jalan lagi setelah HP restart. Nyalakan sakelar Keconnect.", null) { openAutostart() }
                }
            }
            Section("Cara pakai", null) {
                Tip("Kirim file atau link ke Mac", "Ketuk Bagikan di aplikasi mana pun, lalu pilih \"Kirim ke Mac\".")
                Tip("Lihat layar HP di Mac", "Klik ikon Keconnect di menu bar Mac, lalu Tampilkan Layar HP.")
                Tip("Gambar bolak-balik", "Screenshot di HP langsung bisa ditempel di Mac (Cmd+V). Gambar yang disalin di Mac bisa ditempel di HP.")
                Tip("Cari HP", "Dari Mac pilih Bunyikan HP. HP berbunyi keras walau sedang senyap.")
            }
        }
    }

    @Composable
    private fun StatusCard() {
        val connected = ConnectionService.connected
        val paired = ConnectionService.token(this) != null
        val (title, text) = when {
            connected -> "Tersambung ke ${ConnectionService.macName ?: "Mac"}" to "Notifikasi, clipboard, dan file berjalan otomatis."
            ConnectionService.paused -> "Diputus dari Mac" to "Mac tidak memakai HP ini sampai kamu menyambungkan lagi."
            paired -> "Menunggu Mac" to "Pastikan Keconnect di Mac menyala dan HP di Wi-Fi yang sama."
            else -> "Belum dipasangkan" to "Colok HP ke Mac yang menjalankan Keconnect sekali saja."
        }
        Card(
            colors = CardDefaults.cardColors(
                containerColor = if (connected) MaterialTheme.colorScheme.primaryContainer else MaterialTheme.colorScheme.surfaceVariant
            ),
            shape = RoundedCornerShape(20.dp)
        ) {
            Row(Modifier.fillMaxWidth().padding(20.dp), verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.size(12.dp).clip(CircleShape).background(if (connected) Color(0xFF2E9E5B) else Color(0xFFB0B4BC)))
                Spacer(Modifier.width(14.dp))
                Column(Modifier.weight(1f)) {
                    Text(title, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold)
                    Text(text, style = MaterialTheme.typography.bodyMedium)
                }
                if (connected) {
                    Spacer(Modifier.width(8.dp))
                    FilledTonalButton(onClick = { ConnectionService.pause(this@MainActivity) }) { Text("Putuskan") }
                } else if (ConnectionService.paused) {
                    Spacer(Modifier.width(8.dp))
                    FilledTonalButton(onClick = { ConnectionService.resume(this@MainActivity) }) { Text("Sambungkan") }
                }
            }
        }
    }

    @Composable
    private fun Section(title: String, note: String?, content: @Composable () -> Unit) {
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(Modifier.padding(horizontal = 4.dp)) {
                Text(title, style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.primary,
                    modifier = Modifier.weight(1f))
                if (note != null) Text(note, style = MaterialTheme.typography.labelMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            Card(
                colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surfaceContainerLowest),
                shape = RoundedCornerShape(20.dp)
            ) { Column(Modifier.padding(vertical = 4.dp)) { content() } }
        }
    }

    @Composable
    private fun Permission(label: String, description: String, granted: Boolean?, enable: () -> Unit) {
        Row(Modifier.fillMaxWidth().padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(label, style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.Medium)
                Text(description, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            Spacer(Modifier.width(12.dp))
            if (granted == true) {
                Icon(painterResource(R.drawable.ic_check), null, Modifier.size(28.dp).semantics { contentDescription = "Aktif" },
                    tint = Color(0xFF2E9E5B))
            } else {
                FilledTonalButton(onClick = enable) { Text(if (granted == null) "Buka" else "Aktifkan") }
            }
        }
    }

    @Composable
    private fun MacSwitch(title: String, text: String, mac: org.json.JSONObject, key: String) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(title, style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.Medium)
                Text(text, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            Spacer(Modifier.width(12.dp))
            Switch(mac.optBoolean(key), { ConnectionService.setOnMac(key, it) }, Modifier.semantics { contentDescription = title })
        }
    }

    @Composable
    private fun Tip(title: String, text: String) {
        Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 10.dp)) {
            Text(title, style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.Medium)
            Text(text, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }

    private fun notificationsAllowed() =
        Build.VERSION.SDK_INT < 33 ||
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED

    private fun notificationAccess() = NotificationManagerCompat.getEnabledListenerPackages(this).contains(packageName)

    private fun callsAllowed() = listOf(Manifest.permission.READ_PHONE_STATE, Manifest.permission.ANSWER_PHONE_CALLS)
        .all { checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED }

    private fun batteryExempt() = getSystemService(PowerManager::class.java).isIgnoringBatteryOptimizations(packageName)

    private fun openAutostart() {
        val autostart = Intent().setComponent(
            ComponentName("com.miui.securitycenter", "com.miui.permcenter.autostart.AutoStartManagementActivity")
        )
        try {
            startActivity(autostart)
        } catch (_: Exception) {
            startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName")))
        }
    }
}
