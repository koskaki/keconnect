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
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.material3.Button
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.core.app.NotificationManagerCompat

class MainActivity : ComponentActivity() {
    private var refresh by mutableIntStateOf(0)  // naik saat kembali dari Pengaturan → cek izin ulang

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        ConnectionService.start(this)
        setContent { MaterialTheme { Surface { Screen() } } }
    }

    override fun onResume() {
        super.onResume()
        refresh++
    }

    @Composable
    private fun Screen() {
        refresh.let { }  // dibaca agar layar dihitung ulang
        Column(
            Modifier.fillMaxSize().safeDrawingPadding().padding(24.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp)
        ) {
            Text("Keconnect", style = MaterialTheme.typography.headlineMedium)
            Text(
                when {
                    ConnectionService.connected -> "Tersambung ke Mac"
                    ConnectionService.token(this@MainActivity) == null -> "Colok HP ke Mac yang menjalankan Keconnect"
                    else -> "Menunggu Mac…"
                },
                style = MaterialTheme.typography.titleMedium
            )
            Text("Izin", style = MaterialTheme.typography.titleSmall)
            if (Build.VERSION.SDK_INT >= 33) {
                Permission("Notifikasi Keconnect", notificationsAllowed()) {
                    requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1)
                }
            }
            Permission("Akses notifikasi (teruskan ke Mac)", notificationAccess()) {
                startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
            }
            Permission("Angkat/tolak telepon dari Mac", callsAllowed()) {
                requestPermissions(arrayOf(Manifest.permission.READ_PHONE_STATE, Manifest.permission.ANSWER_PHONE_CALLS), 2)
            }
            Text("Suara telepon tetap di HP atau earphone.", style = MaterialTheme.typography.bodySmall)
            Permission("Tetap jalan di latar (penghemat baterai)", batteryExempt()) {
                startActivity(Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, Uri.parse("package:$packageName")))
            }
            if (Build.MANUFACTURER.equals("xiaomi", ignoreCase = true)) {
                // Status Autostart Xiaomi tidak bisa dibaca aplikasi; tombol selalu tampil.
                Permission("Autostart (Xiaomi/POCO)", null) { openAutostart() }
            }
        }
    }

    @Composable
    private fun Permission(label: String, granted: Boolean?, enable: () -> Unit) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(label, Modifier.weight(1f))
            if (granted == true) Text("Aktif", color = MaterialTheme.colorScheme.primary) else Button(onClick = enable) { Text("Aktifkan") }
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
