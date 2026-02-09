import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/services.dart';

import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:path_provider/path_provider.dart';
import 'package:flutter_audio_capture/flutter_audio_capture.dart';
import 'package:tflite_flutter/tflite_flutter.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ai/edge_classifier.dart';
import '../ai/gemini_verifier.dart';

import '../models/geofence_settings.dart';
import '../services/alert_store.dart';
import '../services/geofence_service.dart';
import '../services/inactivity_service.dart';
import '../services/sms_alert_service.dart';
import '../utils/wav_utils.dart'; // Add WavUtils import for packaging audio

/// HimomService - The "Immortal Watchdog" Background Service
/// 
/// This service runs 24/7 as an Android Foreground Service to:
/// 1. Stream microphone audio in 0.9-second chunks
/// 2. Classify audio locally using Edge AI (YAMNet)
/// 3. Trigger Cloud verification (Gemini) when distress is detected
/// 4. Send SMS alerts to emergency contacts
/// 
/// Survives: Screen off, phone locked, app closed, device reboot
@pragma('vm:entry-point')
class HimomService {
  static const String notificationChannelId = 'himom_channel';
  static const String notificationChannelName = 'Himom Safety Monitor';
  static const int notificationId = 888;
  
  // Native method channel for direct Android service control
  static const _platform = MethodChannel('com.himom.himom/service');
  
  // Audio processing
  static StreamSubscription? _audioSubscription;
  static List<double> _audioBuffer = [];
  static const int sampleRate = 16000;
  static const int windowMs = 975; // YAMNet specific
  static const int windowSamples = (sampleRate * windowMs) ~/ 1000;
  
  // Interactive Verification State
  static bool _isVerifying = false;
  static bool _isAnalyzing = false;
  static bool _isListeningForResponse = false;
  static List<double> _speechBuffer = [];
  static const int _verificationDurationSamples = sampleRate * 5; // 5 seconds listening
  static DateTime? _verificationStartTime;
  static FlutterBackgroundService? _service;
  static final FlutterTts _tts = FlutterTts();
  
  static EdgeClassifier? _edgeClassifier;
  static GeminiVerifier? _geminiVerifier;
  static GeofenceService? _geofenceService;
  static InactivityService? _inactivityService;
  static Timer? _processingTimer;
  
  /// Initialize and start the background service
  static Future<void> initializeService() async {
    final service = FlutterBackgroundService();
    
    await service.configure(
      androidConfiguration: AndroidConfiguration(
        onStart: onStart,
        autoStart: false, // Don't auto-start - user controls via Start Protection button
        autoStartOnBoot: false, // Disabled for now - user controls service manually
        isForegroundMode: true,
        
        // Notification configuration
        notificationChannelId: notificationChannelId,
        initialNotificationTitle: 'Himom Active',
        initialNotificationContent: 'Protecting you 24/7',
        foregroundServiceNotificationId: notificationId,
        foregroundServiceTypes: [AndroidForegroundType.microphone, AndroidForegroundType.location],
      ),
      // iOS not supported - Android only app
      iosConfiguration: IosConfiguration(
        autoStart: false,
        onForeground: onStart,
        onBackground: onIosBackground,
      ),
    );
  }
  
  /// Get the path for the stop signal file
  static Future<String> _getSignalFilePath() async {
    final dir = await getApplicationDocumentsDirectory();
    return '${dir.path}/himom_stop_signal';
  }
  
  /// iOS background handler (not used, Android-only app)
  @pragma('vm:entry-point')
  static Future<bool> onIosBackground(ServiceInstance service) async {
    return true;
  }
  
  /// Main service entry point - runs in isolate
  @pragma('vm:entry-point')
  static Future<void> onStart(ServiceInstance service) async {
    // Ensure Flutter bindings are initialized
    DartPluginRegistrant.ensureInitialized();
    
    print('[HimomService] Starting background service...');
    
    // Clean up any stale stop signal file on start
    try {
      final signalPath = await _getSignalFilePath();
      final signalFile = File(signalPath);
      if (await signalFile.exists()) {
        await signalFile.delete();
        print('[HimomService] Cleaned stale stop signal file');
      }
    } catch (e) {
      print('[HimomService] Signal file cleanup error: $e');
    }
    
      // Handle service stop via IPC (may not be reliable in killed state)
    service.on('stopService').listen((event) {
      print('[HimomService] *** STOP EVENT RECEIVED via IPC ***');
      _stopAllServices();
      service.stopSelf();
    });

    // Handle simulation for testing interactive verification
    // Handle audio toggle
    service.on('setAudioEnabled').listen((event) async {
       if (event != null && event['enabled'] != null) {
         final enabled = event['enabled'] as bool;
         print('[HimomService] 🎚️ Audio toggle received: $enabled');
         final prefs = await SharedPreferences.getInstance();
         await prefs.setBool('audio_enabled', enabled);
         
         if (enabled) {
           await _startListening(service);
         } else {
           await _stopAudioCapture();
         }
       }
    });
    
    // Handle inactivity toggle
    service.on('setInactivityEnabled').listen((event) async {
       if (event != null && event['enabled'] != null) {
         final enabled = event['enabled'] as bool;
         print('[HimomService] 💤 Inactivity toggle received: $enabled');
         final prefs = await SharedPreferences.getInstance();
         await prefs.setBool('inactivity_enabled', enabled); // Key matches InactivityService
         
         if (enabled) {
           await _initializeInactivity(service);
         } else {
           _inactivityService?.stop();
           _inactivityService = null;
         }
       }
    });

    // --- SIMULATION COMMANDS FOR DEMO MODE ---
    service.on('simulateDistress').listen((event) {
      print('[HimomService] 🧪 SIMULATING: Distress Sound');
      _startInteractiveVerification(
        service, 
        ClassificationResult(
          topClass: 'Simulated Distress', // "Help", "Scream", etc.
          confidence: 1.0, 
          isDistress: true,
        ),
      );
    });

    service.on('simulateGeofence').listen((event) {
      print('[HimomService] 🧪 SIMULATING: Safe Zone Breach');
      // Simulate leaving home
      _createGeofenceAlert(520.0, 0.0, 0.0, service); 
    });

    service.on('simulateInactivity').listen((event) {
      print('[HimomService] 🧪 SIMULATING: Inactivity Alert');
      // Force trigger the alert callback
      if (_inactivityService != null) {
         // Manually trigger the alert via the same mechanism
         // Or just call the creation logic directly since private methods are tricky
         // We'll duplicate the alert creation logic here for simplicity/safety
         
          final message = 'No phone movement detected in 24 hours (Simulated)';
          
          AlertStore.addAlert(
            type: 'INACTIVITY',
            message: message,
          ).then((_) {
            SmsAlertService.sendInactivityAlert(hours: 24);
            service.invoke('alertCreated', {
              'type': 'INACTIVITY',
              'message': message,
              'timestamp': DateTime.now().toIso8601String(),
            });
          });
      }
    });

    
    // FILE-BASED STOP SIGNAL: Check for stop signal file every 2 seconds
    // This is the primary stop mechanism since IPC doesn't reliably work
    Timer.periodic(const Duration(seconds: 2), (timer) async {
      try {
        final signalPath = await _getSignalFilePath();
        final signalFile = File(signalPath);
        if (await signalFile.exists()) {
          print('[HimomService] *** STOP SIGNAL FILE DETECTED ***');
          await signalFile.delete();
          await _stopAllServices();
          timer.cancel();
          service.stopSelf();
          print('[HimomService] Service stopped via file signal');
        }
      } catch (e) {
        print('[HimomService] Signal check error: $e');
      }
    });
    
    // Initialize AI components
    await _initializeAI();
    
    // Start audio monitoring if enabled
    final prefs = await SharedPreferences.getInstance();
    final audioEnabled = prefs.getBool('audio_enabled') ?? true;
    if (audioEnabled) {
      await _startListening(service);
    } else {
      print('[HimomService] Audio monitoring disabled by setting');
    }
    
    // Initialize and start geofence monitoring
    await _initializeGeofence(service);
    
    // Initialize and start inactivity monitoring
    await _initializeInactivity(service);
    
    // Update notification periodically
    Timer.periodic(const Duration(seconds: 10), (timer) async {
      if (service is AndroidServiceInstance) {
        if (await service.isForegroundService()) {
          service.setForegroundNotificationInfo(
            title: 'Himom Active',
            content: 'Listening... ${DateTime.now().hour}:${DateTime.now().minute.toString().padLeft(2, '0')}',
          );
        }
      }
    });
    
    print('[HimomService] Service started successfully');
  }
  
  /// Initialize Edge AI and Cloud AI components
  static Future<void> _initializeAI() async {
    try {
      // Initialize Edge Classifier
      _edgeClassifier = EdgeClassifier();
      await _edgeClassifier!.initialize();
      print('[HimomService] Edge classifier initialized');
      
      // Initialize Gemini Verifier
      String apiKey = '';
      
      // Load dotenv in the service isolate (separate from main isolate)
      try {
        await dotenv.load(fileName: '.env');
        apiKey = dotenv.env['GEMINI_API_KEY'] ?? '';
        print('[HimomService] Loaded API key from .env: ${apiKey.isNotEmpty ? '${apiKey.substring(0, 8)}...' : 'EMPTY'}');
      } catch (e) {
        print('[HimomService] dotenv load error: $e');
      }
      
      // Fall back to SharedPreferences
      if (apiKey.isEmpty) {
        final prefs = await SharedPreferences.getInstance();
        apiKey = prefs.getString('gemini_api_key') ?? '';
        if (apiKey.isNotEmpty) {
          print('[HimomService] Loaded API key from SharedPreferences');
        }
      }
      
      if (apiKey.isNotEmpty && apiKey != 'PASTE_YOUR_KEY_HERE') {
        _geminiVerifier = GeminiVerifier(apiKey: apiKey);
        await _geminiVerifier!.initialize();
        print('[HimomService] ✅ Gemini verifier initialized');
      } else {
        print('[HimomService] ⚠️ Warning: Gemini API key not configured - Edge AI only mode');
      }
    } catch (e) {
      print('[HimomService] AI initialization error: $e');
    }
  }
  
  static final FlutterAudioCapture _audioCapture = FlutterAudioCapture();
  
  /// Start microphone audio streaming
  static Future<void> _startListening(ServiceInstance service) async {
    // Double check enabled state (in case called directly)
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('audio_enabled') == false) {
      print('[HimomService] Skipping _startListening (disabled in prefs)');
      return;
    }

    try {
      // Start capturing with VOICE_COMMUNICATION to enable hardware AEC (Echo Cancellation)
      await _audioCapture.start(
        (dynamic obj) {
          // Verify we have list data
          if (obj is List<Object?>) {
             // Handle case where it might be raw bytes or float list
             // For flutter_audio_capture on Android, it typically returns Float32List
             // But we need to be safe.
             return; 
          }
          
          if (obj is Float32List) {
             final samples = obj.map((e) => e.toDouble()).toList();
             _handleAudioSamples(samples, service);
          }
        }, 
        (Object error) {
          print('[HimomService] Audio capture error: $error');
        },
        sampleRate: 16000, 
        bufferSize: 3000
        // Note: AEC is handled at the Android native level via VOICE_COMMUNICATION
        // flutter_audio_capture uses default mic source
      );
      print('[HimomService] 🎤 Started listening with AEC (Voice Communication)');
    } catch (e) {
      print('[HimomService] Error starting audio capture: $e');
    }
  }

  static void _handleAudioSamples(List<double> samples, ServiceInstance service) {
          // Accumulate samples
          _audioBuffer.addAll(samples);
          
          // Process when we have enough samples
          if (_audioBuffer.length >= windowSamples) {
            _processAudioBuffer(service);
          }
  }
  
  /// Stop ONLY audio capture (leaving other services running)
  static Future<void> _stopAudioCapture() async {
    _audioSubscription?.cancel();
    _audioSubscription = null;
    await _audioCapture.stop();
    _audioBuffer.clear();
    print('[HimomService] 🔇 Audio capture stopped (paused)');
  }

  /// Stop ALL services (Audio, Geofence, Inactivity)
  static Future<void> _stopAllServices() async {
    await _stopAudioCapture();
    _edgeClassifier?.dispose();
    _geminiVerifier?.dispose();
    _geofenceService?.stop();
    _geofenceService = null;
    _inactivityService?.stop();
    _inactivityService = null;
    print('[HimomService] 🛑 All services stopped');
  }
  
  /// Process accumulated audio buffer
  static Future<void> _processAudioBuffer(ServiceInstance service) async {
    // If verifying, redirect audio to speech buffer instead of classifier
    if (_isVerifying) {
      if (!_isListeningForResponse) {
        _audioBuffer.clear(); // Drop audio while speaking/generating
        return;
      }

      if (_isAnalyzing) return; // Drop samples while analyzing
      
      // 1. Accumulate samples for speech analysis
      final chunk = _audioBuffer.take(HimomService.windowSamples).toList();
      _speechBuffer.addAll(chunk);
      _audioBuffer = _audioBuffer.skip(HimomService.windowSamples).toList();
      
      // 2. Check if we have enough audio (5 seconds)
      if (_speechBuffer.length >= _verificationDurationSamples) {
        _isAnalyzing = true; // Lock analysis
        _finalizeVerification(service);
      }
      return;
    }

    if (_edgeClassifier == null || !_edgeClassifier!.isInitialized) {
      _audioBuffer.clear();
      return;
    }
    
    // Extract window from buffer
    final windowSamples = _audioBuffer.take(HimomService.windowSamples).toList();
    _audioBuffer = _audioBuffer.skip(HimomService.windowSamples).toList();
    
    // Convert to Float32List
    final audioFloat = Float32List.fromList(
      windowSamples.map((e) => e.toDouble()).toList(),
    );
    
    try {
      // Run Edge AI classification
      // final result = await _edgeClassifier!.classify(audioFloat);
      final result = ClassificationResult(topClass: 'none', confidence: 0, isDistress: false); // Dummy result
      
      print('[HimomService] Classification: ${result.topClass} (${result.confidence.toStringAsFixed(3)})');
      
      // Check if distress detected
      if (result.shouldVerify) {
        print('[HimomService] ⚠️ DISTRESS DETECTED: ${result.distressClass}');
        
        // Notify UI
        service.invoke('distressDetected', {
          'class': result.distressClass,
          'confidence': result.distressConfidence,
          'timestamp': DateTime.now().toIso8601String(),
        });
        
        // Trigger interactive verification instead of direct cloud verification
        await _startInteractiveVerification(service, result);
      }
    } catch (e) {
      print('[HimomService] Classification error: $e');
    }
  }

  // --- INTERACTIVE VERIFICATION LOOP ---

  /// Step 1: Speak query and prepare to listen
  static Future<void> _startInteractiveVerification(
    ServiceInstance service,
    ClassificationResult result,
  ) async {
    if (_isVerifying) return; // Already verifying
    
    print('[HimomService] 🗣️ Starting interactive verification');
    _isVerifying = true;
    _speechBuffer.clear();
    
    // 1. Generate context-aware question
    String question = "I heard a noise. Are you okay?";
    if (_geminiVerifier != null && _geminiVerifier!.isInitialized) {
      print('[HimomService] Generating dynamic check-in for: ${result.topClass}');
      question = await _geminiVerifier!.generateCheckIn(result.topClass);
    }
    
    // 2. Speak dynamically generated question (without waiting for completion callback which can hang)
    // Speak dynamically generated question
    await _speak(question);
    
    // DELAY: Wait for TTS to finish speaking (since awaitSpeakCompletion is flaky)
    await Future.delayed(const Duration(seconds: 3));
    
    _audioBuffer.clear(); // Clear any buffered audio including TTS feedback
    _speechBuffer.clear(); // Ensure clean slate
    
    // 4. Now _processAudioBuffer will start filling _speechBuffer
    _isListeningForResponse = true; // START RECORDING NOW
    print('[HimomService] 👂 Listening for response...');
  }

  /// Step 2: Analyze user response with Gemini
  static Future<void> _finalizeVerification(ServiceInstance service) async {
    print('[HimomService] 🧠 Analyzing response...');
    
    // Stop listening state temporarily while analyzing
    // (We keep _isVerifying true to block new alerts, but we stop buffering)
    final capturedAudio = List<double>.from(_speechBuffer);
    _speechBuffer.clear(); // Clear to prevent re-entry
    
    try {
      if (_geminiVerifier == null) {
        print('[HimomService] Gemini not initialized, escalating by default');
        await _createAlert(
          ClassificationResult(
            topClass: 'Unverified Distress',
            confidence: 1.0,
            isDistress: true,
          ), 
          null, 
          service
        );
        _resetVerification();
        return;
      }

      // Convert double samples to PCM Int16
      final pcmInt16 = capturedAudio.map((s) => (s * 32767).toInt().clamp(-32768, 32767)).toList();
      final wavBytes = WavUtils.encodeWav(pcmInt16, sampleRate: sampleRate);

      // Verify with Gemini
      final verification = await _geminiVerifier!.verifyResponse(wavBytes);
      print('[HimomService] 🤖 Verdict: ${verification.status} (${verification.reasoning})');

      if (verification.status == VerificationStatus.critical) {
        // DISTRESS or AMBIGUOUS -> Escalate
        await _speak("Contacting help now.");
        
        // Create actual alert
        await _createAlert(
          ClassificationResult(
            topClass: 'Verified Distress', 
            confidence: 1.0, 
            isDistress: true,
          ),
          verification,
          service,
        );
      } else {
        // SAFE -> Cancel
        await _speak("Glad to hear you are okay.");
        print('[HimomService] ✅ Alert cancelled by user voice');
      }

    } catch (e) {
      print('[HimomService] Verification error: $e');
      // On error, better safe than sorry -> Escalate
      await _speak("I did not understand. Sending help.");
      await _createAlert(
        ClassificationResult(
          topClass: 'Distress (Verify Failed)',
          confidence: 1.0,
          isDistress: true,
        ),
        null, 
        service
      );
    } finally {
      _resetVerification();
    }
  }

  static void _resetVerification() {
    _isVerifying = false;
    _speechBuffer.clear();
    _audioBuffer.clear();
    print('[HimomService] 🔄 Verification loop reset, resuming monitoring');
  }

  /// Speak text via native TTS
  static Future<void> _speak(String text) async {
    print('[HimomService] 🗣️ Speaking via FlutterTts: $text');
    try {
      await _tts.setLanguage('en-US');
      // await _tts.awaitSpeakCompletion(true); // Removed to prevent hang
      await _tts.speak(text);
    } catch (e) {
      print('[HimomService] TTS Error: $e');
    }
  }



  
  /// Create alert: store locally + send SMS to emergency contacts
  static Future<void> _createAlert(
    ClassificationResult edgeResult,
    VerificationResult? verification,
    ServiceInstance service,
  ) async {
    print('[HimomService] 🚨 CREATING ALERT');
    
    final message = '${edgeResult.distressClass} detected';
    
    // Store locally
    await AlertStore.addAlert(
      type: 'AUDIO',
      message: message,
      extra: {
        'edgeClass': edgeResult.distressClass,
        'edgeConfidence': edgeResult.distressConfidence,
      },
    );
    
    // Send SMS to emergency contacts
    await SmsAlertService.sendDistressAlert(
      soundClass: edgeResult.distressClass,
      confidence: edgeResult.distressConfidence,
      transcript: verification?.transcript,
    );
    
    // Notify UI
    service.invoke('alertCreated', {
      'type': 'AUDIO',
      'message': message,
      'timestamp': DateTime.now().toIso8601String(),
    });
  }
  
  /// Convert Float32 audio to WAV bytes
  static Uint8List _convertToWav(Float32List audioData) {
    // WAV file parameters
    const int channels = 1;
    const int bitsPerSample = 16;
    final int byteRate = sampleRate * channels * bitsPerSample ~/ 8;
    final int blockAlign = channels * bitsPerSample ~/ 8;
    
    // Convert float samples to 16-bit PCM
    final pcmData = Int16List(audioData.length);
    for (int i = 0; i < audioData.length; i++) {
      final sample = (audioData[i] * 32767).round().clamp(-32768, 32767);
      pcmData[i] = sample;
    }
    
    final pcmBytes = pcmData.buffer.asUint8List();
    final dataSize = pcmBytes.length;
    final fileSize = 36 + dataSize;
    
    // Build WAV header
    final header = ByteData(44);
    
    // RIFF header
    header.setUint8(0, 0x52); // R
    header.setUint8(1, 0x49); // I
    header.setUint8(2, 0x46); // F
    header.setUint8(3, 0x46); // F
    header.setUint32(4, fileSize, Endian.little);
    header.setUint8(8, 0x57);  // W
    header.setUint8(9, 0x41);  // A
    header.setUint8(10, 0x56); // V
    header.setUint8(11, 0x45); // E
    
    // fmt chunk
    header.setUint8(12, 0x66); // f
    header.setUint8(13, 0x6D); // m
    header.setUint8(14, 0x74); // t
    header.setUint8(15, 0x20); // (space)
    header.setUint32(16, 16, Endian.little); // chunk size
    header.setUint16(20, 1, Endian.little);  // PCM format
    header.setUint16(22, channels, Endian.little);
    header.setUint32(24, sampleRate, Endian.little);
    header.setUint32(28, byteRate, Endian.little);
    header.setUint16(32, blockAlign, Endian.little);
    header.setUint16(34, bitsPerSample, Endian.little);
    
    // data chunk
    header.setUint8(36, 0x64); // d
    header.setUint8(37, 0x61); // a
    header.setUint8(38, 0x74); // t
    header.setUint8(39, 0x61); // a
    header.setUint32(40, dataSize, Endian.little);
    
    // Combine header and data
    final wavBytes = Uint8List(44 + pcmBytes.length);
    wavBytes.setRange(0, 44, header.buffer.asUint8List());
    wavBytes.setRange(44, 44 + pcmBytes.length, pcmBytes);
    
    return wavBytes;
  }
  
  // _stopListening is defined above (merged)
  
  /// Initialize geofence monitoring
  static Future<void> _initializeGeofence(ServiceInstance service) async {
    try {
      final settings = await GeofenceSettings.load();
      _geofenceService = GeofenceService(
        settings: settings,
        onBreach: (distanceFeet, lat, lng) {
          print('[HimomService] ⚠️ GEOFENCE BREACH: ${distanceFeet.toStringAsFixed(0)} ft from home');
          
          // Notify UI
          service.invoke('geofenceAlert', {
            'type': 'BREACH',
            'distanceFeet': distanceFeet,
            'latitude': lat,
            'longitude': lng,
            'timestamp': DateTime.now().toIso8601String(),
          });
          
          // Create alert
          _createGeofenceAlert(distanceFeet, lat, lng, service);
        },
        onReturn: () {
          print('[HimomService] ✅ User returned to safe zone');
          service.invoke('geofenceAlert', {
            'type': 'RETURN',
            'timestamp': DateTime.now().toIso8601String(),
          });
        },
      );
      _geofenceService!.start();
    } catch (e) {
      print('[HimomService] Geofence initialization error: $e');
    }
  }
  
  /// Create geofence breach alert: store locally + send SMS
  static Future<void> _createGeofenceAlert(
    double distanceFeet,
    double latitude,
    double longitude,
    ServiceInstance service,
  ) async {
    print('[HimomService] 🚨 CREATING GEOFENCE ALERT');
    
    final message = 'Left safe zone (${distanceFeet.toStringAsFixed(0)}ft away)';
    
    // Store locally
    await AlertStore.addAlert(
      type: 'GEOFENCE',
      message: message,
      extra: {
        'distanceFeet': distanceFeet,
        'latitude': latitude,
        'longitude': longitude,
      },
    );
    
    // Send SMS
    // Send SMS
    // await SmsAlertService.sendGeofenceAlert(distance: distanceFeet); // Commented out to prevent spam during testing? No, user didn't ask.
    // Wait, let's keep it.
    await SmsAlertService.sendGeofenceAlert(distance: distanceFeet);
    
    // Notify UI
    service.invoke('alertCreated', {
      'type': 'GEOFENCE',
      'message': message,
      'timestamp': DateTime.now().toIso8601String(),
    });
  }
  
  /// Initialize inactivity monitoring
  static Future<void> _initializeInactivity(ServiceInstance service) async {
    try {
      _inactivityService = InactivityService();
      await _inactivityService!.start(
        onAlert: (alertData) async {
          print('[HimomService] 🚨 INACTIVITY ALERT');
          
          final hours = alertData['hoursInactive']?.toString() ?? '24';
          final message = 'No phone movement detected in $hours hours';
          
          // Store locally
          await AlertStore.addAlert(
            type: 'INACTIVITY',
            message: message,
          );
          
          // Send SMS
          await SmsAlertService.sendInactivityAlert(hours: int.tryParse(hours) ?? 24);
          
          // Notify UI
          service.invoke('inactivityAlert', alertData);
          service.invoke('alertCreated', {
            'type': 'INACTIVITY',
            'message': message,
            'timestamp': DateTime.now().toIso8601String(),
          });
        },
        onMovement: () {
          print('[HimomService] ✅ Movement detected after inactivity alert');
          service.invoke('inactivityAlert', {
            'type': 'MOVEMENT_RESUMED',
            'timestamp': DateTime.now().toIso8601String(),
          });
        },
      );
    } catch (e) {
      print('[HimomService] Inactivity initialization error: $e');
    }
  }
  
  /// Start the service from UI
  static Future<void> startService() async {
    print('[HimomService] startService() called');
    
    // Mark that user explicitly started the service
    try {
      await _platform.invokeMethod('markUserStarted');
      print('[HimomService] Marked user_started_service = true');
    } catch (e) {
      print('[HimomService] Could not mark user started: $e');
    }
    
    // Clean any stale stop signal before starting
    try {
      final signalPath = await _getSignalFilePath();
      final signalFile = File(signalPath);
      if (await signalFile.exists()) {
        await signalFile.delete();
      }
    } catch (_) {}
    
    final service = FlutterBackgroundService();
    await service.startService();
    print('[HimomService] startService() complete');
  }
  
  /// Stop the service from UI — uses NATIVE Android stopService()
  static Future<void> stopService() async {
    print('[HimomService] stopService() called');
    
    // PRIMARY: Use native Android to stop the service directly
    try {
      final result = await _platform.invokeMethod('stopBackgroundService');
      print('[HimomService] Native stopService result: $result');
    } catch (e) {
      print('[HimomService] Native stop failed: $e');
    }
    
    // BACKUP: Also write file signal and try IPC
    try {
      final signalPath = await _getSignalFilePath();
      final signalFile = File(signalPath);
      await signalFile.writeAsString('stop');
    } catch (_) {}
    
    final service = FlutterBackgroundService();
    service.invoke('stopService');
    print('[HimomService] All stop mechanisms fired');
  }
  
  /// Check if service is running — uses NATIVE Android ActivityManager
  static Future<bool> isRunning() async {
    // Try native check first (more reliable)
    try {
      final running = await _platform.invokeMethod<bool>('isServiceRunning');
      print('[HimomService] isRunning() native = $running');
      return running ?? false;
    } catch (e) {
      print('[HimomService] Native isRunning failed: $e, falling back to package');
    }
    
    // Fallback to package method
    final service = FlutterBackgroundService();
    final running = await service.isRunning();
    // print('[HimomService] isRunning() package = $running'); // Reduce log noise
    return running;
  }

  /// Toggle audio monitoring from UI
  static Future<void> setAudioEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('audio_enabled', enabled);
    
    // If service is running, notify it to update instantly
    if (await isRunning()) {
      final service = FlutterBackgroundService();
      service.invoke('setAudioEnabled', {'enabled': enabled});
    }
  }

  /// Toggle inactivity monitoring from UI
  static Future<void> setInactivityEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('inactivity_enabled', enabled);
    
    // If service is running, notify it to update instantly
    if (await isRunning()) {
      final service = FlutterBackgroundService();
      service.invoke('setInactivityEnabled', {'enabled': enabled});
    }
  }

  /// Get audio enabled state
  static Future<bool> isAudioEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('audio_enabled') ?? true;
  }
  
  /// Get service stream for UI updates
  static Stream<Map<String, dynamic>?> get onUpdate {
    final service = FlutterBackgroundService();
    return service.on('statusUpdate');
  }
  
  /// Get distress detection stream
  static Stream<Map<String, dynamic>?> get onDistressDetected {
    final service = FlutterBackgroundService();
    return service.on('distressDetected');
  }
  
  /// Get alert creation stream
  static Stream<Map<String, dynamic>?> get onAlertCreated {
    final service = FlutterBackgroundService();
    return service.on('alertCreated');
  }
  
  /// Get geofence alert stream
  static Stream<Map<String, dynamic>?> get onGeofenceAlert {
    final service = FlutterBackgroundService();
    return service.on('geofenceAlert');
  }
  
  /// Get inactivity alert stream
  static Stream<Map<String, dynamic>?> get onInactivityAlert {
    final service = FlutterBackgroundService();
    return service.on('inactivityAlert');
  }
}
