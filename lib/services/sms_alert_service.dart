import 'dart:convert';
import 'dart:ui';
import 'dart:isolate';

import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// SmsAlertService - Sends emergency SMS alerts via Service->UI Bridge
/// 
/// Since background service cannot access MethodChannels easily, we ask UI to do it.
class SmsAlertService {
  
  /// Save emergency contacts
  static Future<void> saveContacts(List<String> contacts) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('emergency_contacts', contacts);
  }

  /// Get saved contacts
  static Future<List<String>> getContacts() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList('emergency_contacts') ?? [];
  }

  /// Send distress alert
  static Future<void> sendDistressAlert({
    String? soundClass, 
    double? confidence,
    String? transcript,
  }) async {
    final detail = transcript != null ? '"$transcript"' : "($soundClass)";
    await _sendAlert('AUDIO', "⚠️ Himom Alert: Distress detected! User said: $detail. Please check on your loved one.");
  }
  
  /// Send geofence alert
  static Future<void> sendGeofenceAlert({
    required double distance,
  }) async {
    await _sendAlert('GEOFENCE', "⚠️ Himom Alert: Left safe zone (${distance.toStringAsFixed(0)}ft away).");
  }
  
  /// Send inactivity alert
  static Future<void> sendInactivityAlert({
    required int hours,
  }) async {
    await _sendAlert('INACTIVITY', "⚠️ Himom Alert: No phone movement detected in $hours hours.");
  }

  /// Internal send method handles batching
  static Future<void> _sendAlert(String type, String message) async {
    final contacts = await getContacts();
    if (contacts.isEmpty) {
      print('[SmsAlert] ⚠️ No emergency contacts found!');
      return;
    }

    final time = DateTime.now().toString().split('.')[0];
    final fullMessage = "$message ($time)";

    for (final contact in contacts) {
      print('[SmsAlert] Requesting UI to send SMS to $contact...');
      
      // Lookup UI isolate port
      final sendPort = IsolateNameServer.lookupPortByName('himom_ui_port');
      
      if (sendPort != null) {
        print('[SmsAlert] Sending SMS request to UI Isolate port...');
        sendPort.send({
          'action': 'send_sms',
          'phone': contact,
          'message': fullMessage,
        });
      } else {
        print('[SmsAlert] ❌ UI Isolate port not found! Is UI running?');
        // Fallback or retry?
        // Since IsolateNameServer is shared across same process, it should be found if UI is alive.
      }
    }
  }
}
