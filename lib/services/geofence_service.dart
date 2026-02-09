import 'dart:async';
import 'dart:math';

import 'package:geolocator/geolocator.dart';

import '../models/geofence_settings.dart';

/// GeofenceService - Safe Zone radius monitoring
/// 
/// Runs inside the background service isolate. Checks GPS position
/// every 30 seconds and fires alerts if the user leaves the safe zone
/// during monitored hours.
class GeofenceService {
  GeofenceSettings _settings;
  Timer? _checkTimer;
  bool _isBreached = false; // Cooldown: only alert once per breach
  
  /// Callback fired when a geofence breach is detected
  final void Function(double distanceFeet, double latitude, double longitude)? onBreach;
  
  /// Callback fired when user returns inside the safe zone
  final void Function()? onReturn;

  GeofenceService({
    required GeofenceSettings settings,
    this.onBreach,
    this.onReturn,
  }) : _settings = settings;

  /// Start periodic geofence checks (every 30 seconds)
  void start() {
    if (!_settings.isEnabled || !_settings.hasHomeLocation) {
      print('[GeofenceService] Not starting: enabled=${_settings.isEnabled}, hasHome=${_settings.hasHomeLocation}');
      return;
    }
    
    print('[GeofenceService] Starting geofence monitoring');
    print('[GeofenceService] Home: ${_settings.homeLatitude}, ${_settings.homeLongitude}');
    print('[GeofenceService] Radius: ${_settings.radiusFeet} ft (${_settings.radiusMeters.toStringAsFixed(1)} m)');
    print('[GeofenceService] Hours: ${_settings.monitorStartHour}:00 - ${_settings.monitorEndHour}:00');
    
    // Check immediately, then every 30 seconds
    _checkGeofence();
    _checkTimer = Timer.periodic(const Duration(seconds: 30), (_) => _checkGeofence());
  }

  /// Stop geofence monitoring
  void stop() {
    _checkTimer?.cancel();
    _checkTimer = null;
    _isBreached = false;
    print('[GeofenceService] Stopped');
  }

  /// Reload settings (called when user changes settings)
  Future<void> reloadSettings() async {
    _settings = await GeofenceSettings.load();
    print('[GeofenceService] Settings reloaded: enabled=${_settings.isEnabled}, radius=${_settings.radiusFeet}ft');
    
    // Restart monitoring with new settings
    stop();
    start();
  }

  /// Core geofence check
  Future<void> _checkGeofence() async {
    // Skip if not within monitoring hours
    if (!_settings.isWithinMonitoringHours) {
      return;
    }
    
    try {
      // Get current position
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );

      // Calculate distance from home
      final distanceMeters = _haversineDistance(
        _settings.homeLatitude!,
        _settings.homeLongitude!,
        position.latitude,
        position.longitude,
      );
      
      final distanceFeet = distanceMeters / 0.3048;
      
      if (distanceMeters > _settings.radiusMeters) {
        // OUTSIDE safe zone
        if (!_isBreached) {
          _isBreached = true;
          print('[GeofenceService] ⚠️ BREACH! Distance: ${distanceFeet.toStringAsFixed(0)} ft (limit: ${_settings.radiusFeet.toStringAsFixed(0)} ft)');
          onBreach?.call(distanceFeet, position.latitude, position.longitude);
        }
      } else {
        // INSIDE safe zone
        if (_isBreached) {
          _isBreached = false;
          print('[GeofenceService] ✅ User returned to safe zone');
          onReturn?.call();
        }
      }
    } catch (e) {
      print('[GeofenceService] GPS error: $e');
    }
  }

  /// Haversine formula — distance between two lat/lng points in meters
  static double _haversineDistance(
    double lat1, double lon1,
    double lat2, double lon2,
  ) {
    const double earthRadius = 6371000; // meters
    
    final dLat = _toRadians(lat2 - lat1);
    final dLon = _toRadians(lon2 - lon1);
    
    final a = sin(dLat / 2) * sin(dLat / 2) +
        cos(_toRadians(lat1)) * cos(_toRadians(lat2)) *
        sin(dLon / 2) * sin(dLon / 2);
    
    final c = 2 * atan2(sqrt(a), sqrt(1 - a));
    
    return earthRadius * c;
  }

  static double _toRadians(double degrees) => degrees * pi / 180;
}
