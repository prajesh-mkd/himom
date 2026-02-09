import 'dart:io';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

/// PermissionService - Handles runtime permission requests
/// 
/// Required permissions for Himom:
/// - Microphone: For audio monitoring
/// - Notification: For foreground service and alerts
/// - Ignore Battery Optimizations: Prevent app from being killed
class PermissionService {
  /// Check if all required permissions are granted
  static Future<bool> hasAllPermissions() async {
    final microphone = await Permission.microphone.isGranted;
    final notification = await Permission.notification.isGranted;
    final location = await Permission.location.isGranted;
    
    // Battery optimization is special - check if ignored
    final batteryOptimization = await Permission.ignoreBatteryOptimizations.isGranted;
    
    final sms = await Permission.sms.isGranted;
    
    return microphone && notification && batteryOptimization && location && sms;
  }
  
  /// Request all required permissions
  static Future<PermissionResult> requestAllPermissions() async {
    final results = PermissionResult();
    
    // Request microphone permission
    results.microphone = await Permission.microphone.request();
    
    // Request notification permission (Android 13+)
    results.notification = await Permission.notification.request();
    
    // Request location permission
    results.location = await Permission.location.request();
    
    // Request background location (must be requested AFTER foreground location)
    if (results.location.isGranted) {
      results.locationAlways = await Permission.locationAlways.request();
    }
    
    // Request battery optimization exemption
    results.batteryOptimization = await Permission.ignoreBatteryOptimizations.request();

    // Request SMS permission
    results.sms = await Permission.sms.request();
    
    return results;
  }

  /// Request Core permissions (Mic, Notification, Battery)
  static Future<PermissionResult> requestCorePermissions() async {
    final results = PermissionResult();
    results.microphone = await Permission.microphone.request();
    results.notification = await Permission.notification.request();
    results.batteryOptimization = await Permission.ignoreBatteryOptimizations.request();
    return results;
  }

  /// Request SMS permission
  static Future<PermissionStatus> requestSms() async {
    return await Permission.sms.request();
  }

  
  /// Request microphone permission
  static Future<PermissionStatus> requestMicrophone() async {
    return await Permission.microphone.request();
  }
  
  /// Request notification permission
  static Future<PermissionStatus> requestNotification() async {
    return await Permission.notification.request();
  }
  
  /// Request battery optimization exemption
  static Future<PermissionStatus> requestBatteryOptimization() async {
    return await Permission.ignoreBatteryOptimizations.request();
  }
  
  /// Check individual permission status
  static Future<PermissionStatus> checkMicrophone() async {
    return await Permission.microphone.status;
  }
  
  static Future<PermissionStatus> checkNotification() async {
    return await Permission.notification.status;
  }
  
  static Future<PermissionStatus> checkBatteryOptimization() async {
    return await Permission.ignoreBatteryOptimizations.status;
  }
  
  /// Open app settings if permission is permanently denied
  static Future<bool> openSettings() async {
    return await openAppSettings();
  }
  
  /// Show permission explanation dialog
  static Future<bool> showPermissionDialog(
    BuildContext context, {
    required String title,
    required String message,
    required String permissionName,
  }) async {
    return await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(message),
            const SizedBox(height: 16),
            Text(
              'This permission is required for Himom to protect you.',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: Colors.blue[700],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Not Now'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Grant Permission'),
          ),
        ],
      ),
    ) ?? false;
  }
  
  /// Show battery optimization explanation
  static Future<void> showBatteryOptimizationGuide(BuildContext context) async {
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Keep Himom Running'),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'To ensure Himom can protect you 24/7, please enable "Unrestricted" battery usage:',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            SizedBox(height: 16),
            Text('1. Tap "Open Settings" below'),
            Text('2. Scroll down to "App battery usage" (or just "Battery")'),
            Text('3. Select "Unrestricted" or "Don\'t optimize"'),
            SizedBox(height: 16),
            Text(
              'This prevents the system from killing Himom in the background.',
              style: TextStyle(fontStyle: FontStyle.italic),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Later'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              openAppSettings();
            },
            child: const Text('Open Settings'),
          ),
        ],
      ),
    );
  }
  
  /// Check OEM-specific restrictions (Xiaomi, Huawei, etc.)
  static Future<void> showOemRestrictionGuide(BuildContext context) async {
    // Detect manufacturer
    final manufacturer = await _getDeviceManufacturer();
    
    String? guide;
    
    switch (manufacturer.toLowerCase()) {
      case 'xiaomi':
      case 'redmi':
      case 'poco':
        guide = '''
Xiaomi devices may kill background apps. Please:
1. Go to Settings > Apps > Himom
2. Enable "Autostart"
3. Set "Battery saver" to "No restrictions"
4. Lock Himom in Recent Apps (swipe down on the app card)
''';
        break;
      
      case 'huawei':
      case 'honor':
        guide = '''
Huawei devices may kill background apps. Please:
1. Go to Settings > Apps > Himom
2. Tap "Battery" and select "Unrestricted"
3. Go to Settings > Battery > App launch
4. Set Himom to "Manage manually" and enable all options
''';
        break;
      
      case 'oppo':
      case 'realme':
      case 'oneplus':
        guide = '''
OPPO/OnePlus devices may kill background apps. Please:
1. Go to Settings > Battery > Himom
2. Disable "Optimize battery use"
3. Go to Settings > Apps > Himom > Battery
4. Allow "Background activity"
''';
        break;
      
      case 'samsung':
        guide = '''
Samsung devices may put apps to sleep. Please:
1. Go to Settings > Battery > Himom
2. Select "Unrestricted"
3. Go to Settings > Device care > Battery > Himom
4. Disable "Put app to sleep when not in use"
''';
        break;
    }
    
    if (guide != null) {
      await showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('$manufacturer Device Detected'),
          content: SingleChildScrollView(
            child: Text(guide!),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Got it'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(context);
                openAppSettings();
              },
              child: const Text('Open Settings'),
            ),
          ],
        ),
      );
    }
  }
  
  /// Get device manufacturer
  static Future<String> _getDeviceManufacturer() async {
    // Use device_info_plus for production
    // For now, return platform default
    if (Platform.isAndroid) {
      return 'unknown'; // Would use deviceInfo.manufacturer
    }
    return 'unknown';
  }
}


class PermissionResult {
  PermissionStatus microphone = PermissionStatus.denied;
  PermissionStatus notification = PermissionStatus.denied;
  PermissionStatus location = PermissionStatus.denied;
  PermissionStatus locationAlways = PermissionStatus.denied;
  PermissionStatus batteryOptimization = PermissionStatus.denied;
  PermissionStatus sms = PermissionStatus.denied;
  
  bool get allGranted =>
      microphone.isGranted &&
      notification.isGranted &&
      location.isGranted &&
      sms.isGranted &&
      batteryOptimization.isGranted;
  
  bool get hasAnyDenied =>
      microphone.isDenied ||
      notification.isDenied ||
      location.isDenied ||
      sms.isDenied ||
      batteryOptimization.isDenied;
  
  bool get hasPermanentlyDenied =>
      microphone.isPermanentlyDenied ||
      notification.isPermanentlyDenied ||
      location.isPermanentlyDenied ||
      sms.isPermanentlyDenied;
}
