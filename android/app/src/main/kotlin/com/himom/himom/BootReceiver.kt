package com.himom.himom

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log

/**
 * BootReceiver - Restart Himom service after device reboot
 * 
 * This ensures the safety monitoring continues even after:
 * - Device restart
 * - System updates
 * - Power cycles
 */
class BootReceiver : BroadcastReceiver() {
    companion object {
        private const val TAG = "HimomBootReceiver"
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_BOOT_COMPLETED ||
            intent.action == "android.intent.action.QUICKBOOT_POWERON") {
            
            Log.d(TAG, "Boot completed - Starting Himom background service")
            
            try {
                val serviceIntent = Intent(context, id.flutter.flutter_background_service.BackgroundService::class.java)
                context.startForegroundService(serviceIntent)
                Log.d(TAG, "Himom service started successfully after boot")
            } catch (e: Exception) {
                Log.e(TAG, "Failed to start Himom service after boot: ${e.message}")
            }
        }
    }
}
