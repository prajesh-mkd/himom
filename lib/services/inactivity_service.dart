import 'dart:async';
import 'dart:math';

import 'package:sensors_plus/sensors_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// InactivityService - Detects prolonged phone inactivity
/// 
/// Monitors accelerometer for movement. If no significant movement
/// is detected for 24 hours, fires an alert to the guardian.
/// 
/// Works by:
/// 1. Sampling accelerometer every 5 minutes
/// 2. Comparing readings against a movement threshold
/// 3. Storing last movement timestamp in SharedPreferences
/// 4. Alerting after 24 hours of no movement
class InactivityService {
  // SharedPreferences keys
  static const String _keyLastMovement = 'inactivity_last_movement';
  static const String _keyEnabled = 'inactivity_enabled';
  static const String _keyThresholdHours = 'inactivity_threshold_hours';
  
  // Defaults
  static const int defaultThresholdHours = 24;
  static const double _movementThreshold = 0.5; // m/s² delta to count as movement
  
  Timer? _checkTimer;
  StreamSubscription? _accelSubscription;
  bool _alertFired = false;
  
  // Last known accelerometer values
  double _lastX = 0.0;
  double _lastY = 0.0;
  double _lastZ = 0.0;
  bool _hasBaseline = false;
  
  // Callbacks
  Function(Map<String, dynamic>)? onInactivityAlert;
  Function()? onMovementDetected;
  
  /// Start monitoring for inactivity
  Future<void> start({
    required Function(Map<String, dynamic>) onAlert,
    Function()? onMovement,
  }) async {
    onInactivityAlert = onAlert;
    onMovementDetected = onMovement;
    
    final prefs = await SharedPreferences.getInstance();
    final enabled = prefs.getBool(_keyEnabled) ?? true; // Enabled by default
    
    if (!enabled) {
      print('[InactivityService] Disabled by user settings');
      return;
    }
    
    // Initialize last movement to now if not set
    final lastMovement = prefs.getInt(_keyLastMovement);
    if (lastMovement == null) {
      await _recordMovement();
    }
    
    // Start periodic accelerometer sampling (every 5 minutes)
    _startAccelerometerSampling();
    
    // Start periodic inactivity check (every 30 minutes)
    _checkTimer = Timer.periodic(const Duration(minutes: 30), (_) {
      _checkInactivity();
    });
    
    print('[InactivityService] ✅ Monitoring started (threshold: ${await getThresholdHours()}h)');
  }
  
  /// Sample accelerometer briefly to check for movement
  void _startAccelerometerSampling() {
    // Take a 2-second sample every 5 minutes
    Timer.periodic(const Duration(minutes: 5), (_) {
      _takeSample();
    });
    
    // Take initial sample immediately
    _takeSample();
  }
  
  /// Take a brief accelerometer sample
  void _takeSample() {
    int sampleCount = 0;
    const maxSamples = 10;
    
    _accelSubscription?.cancel();
    _accelSubscription = accelerometerEventStream(
      samplingPeriod: const Duration(milliseconds: 200),
    ).listen((event) {
      sampleCount++;
      
      if (!_hasBaseline) {
        // First reading — set baseline
        _lastX = event.x;
        _lastY = event.y;
        _lastZ = event.z;
        _hasBaseline = true;
      } else {
        // Calculate delta from last reading
        final dx = (event.x - _lastX).abs();
        final dy = (event.y - _lastY).abs();
        final dz = (event.z - _lastZ).abs();
        final totalDelta = sqrt(dx * dx + dy * dy + dz * dz);
        
        if (totalDelta > _movementThreshold) {
          // Movement detected!
          _recordMovement();
          
          if (_alertFired) {
            _alertFired = false;
            onMovementDetected?.call();
            print('[InactivityService] Movement detected after alert — reset');
          }
        }
        
        // Update baseline
        _lastX = event.x;
        _lastY = event.y;
        _lastZ = event.z;
      }
      
      // Stop after enough samples
      if (sampleCount >= maxSamples) {
        _accelSubscription?.cancel();
        _accelSubscription = null;
      }
    });
    
    // Safety timeout — cancel after 5 seconds regardless
    Future.delayed(const Duration(seconds: 5), () {
      _accelSubscription?.cancel();
      _accelSubscription = null;
    });
  }
  
  /// Record current time as last movement
  Future<void> _recordMovement() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyLastMovement, DateTime.now().millisecondsSinceEpoch);
  }
  
  /// Check if inactivity threshold has been exceeded
  Future<void> _checkInactivity() async {
    final prefs = await SharedPreferences.getInstance();
    final lastMovement = prefs.getInt(_keyLastMovement);
    
    if (lastMovement == null) {
      await _recordMovement();
      return;
    }
    
    final thresholdHours = prefs.getInt(_keyThresholdHours) ?? defaultThresholdHours;
    final elapsed = DateTime.now().millisecondsSinceEpoch - lastMovement;
    final elapsedHours = elapsed / (1000 * 60 * 60);
    
    print('[InactivityService] Last movement: ${elapsedHours.toStringAsFixed(1)}h ago (threshold: ${thresholdHours}h)');
    
    if (elapsedHours >= thresholdHours && !_alertFired) {
      _alertFired = true;
      
      onInactivityAlert?.call({
        'type': 'INACTIVITY',
        'status': 'OPEN',
        'lastMovementHoursAgo': elapsedHours.toStringAsFixed(1),
        'thresholdHours': thresholdHours,
        'timestamp': DateTime.now().toIso8601String(),
      });
      
      print('[InactivityService] 🚨 INACTIVITY ALERT — no movement for ${elapsedHours.toStringAsFixed(1)} hours');
    }
  }
  
  /// Stop monitoring
  void stop() {
    _checkTimer?.cancel();
    _checkTimer = null;
    _accelSubscription?.cancel();
    _accelSubscription = null;
    print('[InactivityService] Stopped');
  }
  
  // --- Settings API ---
  
  /// Get whether inactivity detection is enabled
  static Future<bool> isEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyEnabled) ?? true;
  }
  
  /// Set whether inactivity detection is enabled
  static Future<void> setEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyEnabled, enabled);
  }
  
  /// Get threshold hours
  static Future<int> getThresholdHours() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_keyThresholdHours) ?? defaultThresholdHours;
  }
  
  /// Set threshold hours
  static Future<void> setThresholdHours(int hours) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyThresholdHours, hours);
  }
  
  /// Get last movement time
  static Future<DateTime?> getLastMovementTime() async {
    final prefs = await SharedPreferences.getInstance();
    final ms = prefs.getInt(_keyLastMovement);
    return ms != null ? DateTime.fromMillisecondsSinceEpoch(ms) : null;
  }
}
