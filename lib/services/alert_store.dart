import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// AlertStore - Local alert history using SharedPreferences
/// 
/// Stores alerts as a JSON list. Replaces Firestore alert storage.
/// Keeps last 50 alerts to prevent unbounded growth.
class AlertStore {
  static const String _keyAlerts = 'alert_history';
  static const int _maxAlerts = 50;
  
  /// Add a new alert
  static Future<void> addAlert({
    required String type,
    required String message,
    Map<String, dynamic>? extra,
  }) async {
    final alerts = await getAlerts();
    
    alerts.insert(0, {
      'id': DateTime.now().millisecondsSinceEpoch.toString(),
      'type': type,
      'message': message,
      'timestamp': DateTime.now().toIso8601String(),
      'status': 'OPEN',
      ...?extra,
    });
    
    // Keep only the most recent alerts
    if (alerts.length > _maxAlerts) {
      alerts.removeRange(_maxAlerts, alerts.length);
    }
    
    await _save(alerts);
  }
  
  /// Get all stored alerts
  static Future<List<Map<String, dynamic>>> getAlerts() async {
    final prefs = await SharedPreferences.getInstance();
    final json = prefs.getString(_keyAlerts);
    if (json == null) return [];
    
    final list = jsonDecode(json) as List;
    return list.cast<Map<String, dynamic>>();
  }
  
  /// Resolve (dismiss) an alert
  static Future<void> resolveAlert(String id) async {
    final alerts = await getAlerts();
    final index = alerts.indexWhere((a) => a['id'] == id);
    if (index >= 0) {
      alerts[index]['status'] = 'RESOLVED';
      await _save(alerts);
    }
  }
  
  /// Clear all alerts
  static Future<void> clearAll() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyAlerts);
  }
  
  /// Get count of open alerts
  static Future<int> openCount() async {
    final alerts = await getAlerts();
    return alerts.where((a) => a['status'] == 'OPEN').length;
  }
  
  static Future<void> _save(List<Map<String, dynamic>> alerts) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyAlerts, jsonEncode(alerts));
  }
}
