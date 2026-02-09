package com.himom.himom

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity(), android.speech.tts.TextToSpeech.OnInitListener {
    private val CHANNEL = "com.himom.himom/service"
    // Use our OWN prefs namespace so the package's onStartCommand can't overwrite our flags
    private val OUR_PREFS = "himom_service_control"
    private var tts: android.speech.tts.TextToSpeech? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        
        // Initialize TTS
        tts = android.speech.tts.TextToSpeech(this, this)
        
        // On every app startup: mark that the user has NOT started the service yet
        // This is separate from the package's SharedPreferences to avoid conflicts
        val prefs = getSharedPreferences(OUR_PREFS, Context.MODE_PRIVATE)
        prefs.edit().putBoolean("user_started_service", false).commit()
        
        // Cancel any pending WatchdogReceiver alarms from previous sessions
        cancelWatchdog()
        
        // Also set the package's flag to prevent WatchdogReceiver from auto-starting
        val pkgPrefs = getSharedPreferences("id.flutter.background_service", Context.MODE_PRIVATE)
        pkgPrefs.edit().putBoolean("is_manually_stopped", true).commit()
        
        android.util.Log.d("HimomNative", "Startup: user_started=false, is_manually_stopped=true, watchdog cancelled")
        
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "stopBackgroundService" -> {
                    try {
                        // Mark user has NOT started the service
                        val ourPrefs = getSharedPreferences(OUR_PREFS, Context.MODE_PRIVATE)
                        ourPrefs.edit().putBoolean("user_started_service", false).commit()
                        
                        // Set the package's flag
                        val pkgPrefs = getSharedPreferences("id.flutter.background_service", Context.MODE_PRIVATE)
                        pkgPrefs.edit().putBoolean("is_manually_stopped", true).commit()
                        
                        // Cancel the WatchdogReceiver alarm
                        cancelWatchdog()
                        
                        // Stop the foreground service
                        val serviceIntent = Intent(this, id.flutter.flutter_background_service.BackgroundService::class.java)
                        stopService(serviceIntent)
                        android.util.Log.d("HimomNative", "Service stopped: user_started=false, watchdog cancelled")
                        
                        result.success(true)
                    } catch (e: Exception) {
                        android.util.Log.e("HimomNative", "Failed to stop service: ${e.message}")
                        result.error("STOP_FAILED", e.message, null)
                    }
                }
                "isServiceRunning" -> {
                    try {
                        // Check OUR flag (not the package's, since onStartCommand overwrites it)
                        val ourPrefs = getSharedPreferences(OUR_PREFS, Context.MODE_PRIVATE)
                        val userStarted = ourPrefs.getBoolean("user_started_service", false)
                        
                        if (!userStarted) {
                            // User hasn't explicitly started - report not running
                            // Also lazily clean up any zombie service
                            try {
                                val serviceIntent = Intent(this, id.flutter.flutter_background_service.BackgroundService::class.java)
                                stopService(serviceIntent)
                                cancelWatchdog()
                                val pkgPrefs = getSharedPreferences("id.flutter.background_service", Context.MODE_PRIVATE)
                                pkgPrefs.edit().putBoolean("is_manually_stopped", true).commit()
                            } catch (_: Exception) {}
                            android.util.Log.d("HimomNative", "isServiceRunning: false (user hasn't started)")
                            result.success(false)
                        } else {
                            // User explicitly started - check ActivityManager
                            val manager = getSystemService(ACTIVITY_SERVICE) as android.app.ActivityManager
                            @Suppress("DEPRECATION")
                            val running = manager.getRunningServices(Int.MAX_VALUE)
                                .any { it.service.className == "id.flutter.flutter_background_service.BackgroundService" }
                            android.util.Log.d("HimomNative", "isServiceRunning: $running (user started, ActivityManager)")
                            result.success(running)
                        }
                    } catch (e: Exception) {
                        result.error("CHECK_FAILED", e.message, null)
                    }
                }
                "markUserStarted" -> {
                    // Called when user explicitly taps "Start Protection"
                    val ourPrefs = getSharedPreferences(OUR_PREFS, Context.MODE_PRIVATE)
                    ourPrefs.edit().putBoolean("user_started_service", true).commit()
                    android.util.Log.d("HimomNative", "Marked user_started_service = true")
                    result.success(true)
                }
                "sendSms" -> {
                    try {
                        val phone = call.argument<String>("phone") ?: ""
                        val message = call.argument<String>("message") ?: ""
                        
                        if (phone.isEmpty() || message.isEmpty()) {
                            result.error("INVALID_ARGS", "Phone and message required", null)
                            return@setMethodCallHandler
                        }
                        
                        val smsManager = android.telephony.SmsManager.getDefault()
                        val parts = smsManager.divideMessage(message)
                        if (parts.size > 1) {
                            smsManager.sendMultipartTextMessage(phone, null, parts, null, null)
                        } else {
                            smsManager.sendTextMessage(phone, null, message, null, null)
                        }
                        android.util.Log.d("HimomNative", "SMS sent to $phone")
                        result.success(true)
                    } catch (e: Exception) {
                        android.util.Log.e("HimomNative", "SMS send failed: ${e.message}")
                        result.error("SMS_FAILED", e.message, null)
                    }
                }
                "speak" -> {
                    val text = call.argument<String>("text") ?: ""
                    if (text.isNotEmpty()) {
                        tts?.speak(text, android.speech.tts.TextToSpeech.QUEUE_FLUSH, null, null)
                        result.success(true)
                    } else {
                        result.error("INVALID_ARGS", "Text required", null)
                    }
                }
                "stopSpeaking" -> {
                    tts?.stop()
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }
    
    override fun onInit(status: Int) {
        if (status == android.speech.tts.TextToSpeech.SUCCESS) {
            val result = tts?.setLanguage(java.util.Locale.US)
            if (result == android.speech.tts.TextToSpeech.LANG_MISSING_DATA || result == android.speech.tts.TextToSpeech.LANG_NOT_SUPPORTED) {
                android.util.Log.e("HimomNative", "TTS Language not supported")
            }
        } else {
            android.util.Log.e("HimomNative", "TTS Initialization failed")
        }
    }
    
    override fun onDestroy() {
        if (tts != null) {
            tts?.stop()
            tts?.shutdown()
        }
        super.onDestroy()
    }

    private fun cancelWatchdog() {
        try {
            val watchdogIntent = Intent(this, Class.forName("id.flutter.flutter_background_service.WatchdogReceiver"))
            watchdogIntent.action = "id.flutter.background_service.RESPAWN"
            val pi = PendingIntent.getBroadcast(
                this, 111, watchdogIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE
            )
            val alarmManager = getSystemService(ALARM_SERVICE) as AlarmManager
            alarmManager.cancel(pi)
        } catch (e: Exception) {
            android.util.Log.w("HimomNative", "Could not cancel watchdog: ${e.message}")
        }
    }
}
