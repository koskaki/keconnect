package com.keconnect.android

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** HP menyala → layanan sambungan jalan lagi (bila pernah disiapkan Mac). */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_BOOT_COMPLETED) ConnectionService.start(context)
    }
}
