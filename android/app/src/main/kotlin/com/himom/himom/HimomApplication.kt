package com.himom.himom

import android.app.Application
import android.app.NotificationChannel
import android.app.NotificationManager
import android.os.Build

/**
 * HimomApplication - Custom Application class
 * 
 * Ensures the notification channel is created BEFORE any foreground service starts.
 * This is required on Android 13+ due to stricter notification requirements.
 */
class HimomApplication : Application() {
    
    companion object {
        const val CHANNEL_ID = "himom_channel"
        const val CHANNEL_NAME = "Himom Safety Monitor"
    }
    
    override fun onCreate() {
        super.onCreate()
        createNotificationChannel()
    }
    
    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                CHANNEL_NAME,
                NotificationManager.IMPORTANCE_LOW // Low importance = no sound
            ).apply {
                description = "Himom background safety monitoring notification"
                setShowBadge(false)
            }
            
            val notificationManager = getSystemService(NotificationManager::class.java)
            notificationManager.createNotificationChannel(channel)
        }
    }
}
