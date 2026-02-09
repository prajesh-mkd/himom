import 'package:shared_preferences/shared_preferences.dart';

/// GeofenceSettings - Configuration for safe zone radius check
/// 
/// Stored in SharedPreferences for cross-isolate persistence.
class GeofenceSettings {
  static const String _keyEnabled = 'geofence_enabled';
  static const String _keyHomeLat = 'geofence_home_lat';
  static const String _keyHomeLng = 'geofence_home_lng';
  static const String _keyRadiusFeet = 'geofence_radius_feet';
  static const String _keyStartHour = 'geofence_start_hour';
  static const String _keyEndHour = 'geofence_end_hour';

  /// Whether geofence monitoring is enabled
  final bool isEnabled;

  /// Home location (safe zone center)
  final double? homeLatitude;
  final double? homeLongitude;

  /// Radius in feet (default 500)
  final double radiusFeet;

  /// Monitoring time window (24h format)
  /// Default: 22 (10 PM) to 6 (6 AM)
  final int monitorStartHour;
  final int monitorEndHour;

  const GeofenceSettings({
    this.isEnabled = false,
    this.homeLatitude,
    this.homeLongitude,
    this.radiusFeet = 500,
    this.monitorStartHour = 22,
    this.monitorEndHour = 6,
  });

  /// Whether a home location has been set
  bool get hasHomeLocation => homeLatitude != null && homeLongitude != null;

  /// Radius in meters (for Haversine calculation)
  double get radiusMeters => radiusFeet * 0.3048;

  /// Check if the current time falls within the monitoring window
  bool get isWithinMonitoringHours {
    final now = DateTime.now();
    final hour = now.hour;

    if (monitorStartHour > monitorEndHour) {
      // Overnight window (e.g., 22:00 → 06:00)
      return hour >= monitorStartHour || hour < monitorEndHour;
    } else {
      // Same-day window (e.g., 08:00 → 18:00)
      return hour >= monitorStartHour && hour < monitorEndHour;
    }
  }

  /// Load settings from SharedPreferences
  static Future<GeofenceSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    
    final hasLat = prefs.containsKey(_keyHomeLat);
    final hasLng = prefs.containsKey(_keyHomeLng);

    return GeofenceSettings(
      isEnabled: prefs.getBool(_keyEnabled) ?? false,
      homeLatitude: hasLat ? prefs.getDouble(_keyHomeLat) : null,
      homeLongitude: hasLng ? prefs.getDouble(_keyHomeLng) : null,
      radiusFeet: prefs.getDouble(_keyRadiusFeet) ?? 500,
      monitorStartHour: prefs.getInt(_keyStartHour) ?? 22,
      monitorEndHour: prefs.getInt(_keyEndHour) ?? 6,
    );
  }

  /// Save settings to SharedPreferences
  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    
    await prefs.setBool(_keyEnabled, isEnabled);
    if (homeLatitude != null) await prefs.setDouble(_keyHomeLat, homeLatitude!);
    if (homeLongitude != null) await prefs.setDouble(_keyHomeLng, homeLongitude!);
    await prefs.setDouble(_keyRadiusFeet, radiusFeet);
    await prefs.setInt(_keyStartHour, monitorStartHour);
    await prefs.setInt(_keyEndHour, monitorEndHour);
  }

  /// Create a copy with modified fields
  GeofenceSettings copyWith({
    bool? isEnabled,
    double? homeLatitude,
    double? homeLongitude,
    double? radiusFeet,
    int? monitorStartHour,
    int? monitorEndHour,
  }) {
    return GeofenceSettings(
      isEnabled: isEnabled ?? this.isEnabled,
      homeLatitude: homeLatitude ?? this.homeLatitude,
      homeLongitude: homeLongitude ?? this.homeLongitude,
      radiusFeet: radiusFeet ?? this.radiusFeet,
      monitorStartHour: monitorStartHour ?? this.monitorStartHour,
      monitorEndHour: monitorEndHour ?? this.monitorEndHour,
    );
  }
}
