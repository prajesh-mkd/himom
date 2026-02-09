import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../models/geofence_settings.dart';
import '../services/himom_service.dart';
import '../theme/himom_theme.dart';
import 'dart:async';

/// SafeZoneScreen - Configure geofence safe zone settings
/// 
/// Allows the user (or guardian) to:
/// - Set current location as "home"
/// - Adjust radius (100-2000 ft, default 500)
/// - Set monitoring hours
/// - Enable/disable geofence monitoring
class SafeZoneScreen extends StatefulWidget {
  const SafeZoneScreen({super.key});

  @override
  State<SafeZoneScreen> createState() => _SafeZoneScreenState();
}

class _SafeZoneScreenState extends State<SafeZoneScreen> {
  GeofenceSettings _settings = const GeofenceSettings();
  bool _isLoading = true;

  bool _isGettingLocation = false;
  bool _isServiceRunning = false;
  Timer? _statusTimer;

  @override
  void initState() {
    super.initState();
    _loadSettings();
    _checkServiceStatus();
    _statusTimer = Timer.periodic(const Duration(seconds: 2), (_) => _checkServiceStatus());
  }

  @override
  void dispose() {
    _statusTimer?.cancel();
    super.dispose();
  }

  Future<void> _checkServiceStatus() async {
    final running = await HimomService.isRunning();
    if (mounted && running != _isServiceRunning) {
      setState(() => _isServiceRunning = running);
    }
  }

  Future<void> _loadSettings() async {
    final settings = await GeofenceSettings.load();
    if (mounted) {
      setState(() {
        _settings = settings;
        _isLoading = false;
      });
    }
  }



  Future<void> _setCurrentLocation() async {
    setState(() => _isGettingLocation = true);

    try {
      // Check if location services are enabled
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('Please enable Location Services'),
              backgroundColor: HimomTheme.statusCritical,
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          );
        }
        setState(() => _isGettingLocation = false);
        return;
      }

      // Check permission
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: const Text('Location permission denied'),
                backgroundColor: HimomTheme.statusCritical,
                behavior: SnackBarBehavior.floating,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            );
          }
          setState(() => _isGettingLocation = false);
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('Location permission permanently denied. Please enable in Settings.'),
              backgroundColor: HimomTheme.statusCritical,
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          );
        }
        setState(() => _isGettingLocation = false);
        return;
      }

      // Get current position
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );

      setState(() {
        _settings = _settings.copyWith(
          homeLatitude: position.latitude,
          homeLongitude: position.longitude,
        );
        _isGettingLocation = false;
      });

      // Auto-save after setting location
      await _settings.save();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Home location set: ${position.latitude.toStringAsFixed(4)}, ${position.longitude.toStringAsFixed(4)}'),
            backgroundColor: HimomTheme.secondaryGreen,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error getting location: $e'),
            backgroundColor: HimomTheme.statusCritical,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        );
      }
      setState(() => _isGettingLocation = false);
    }
  }

  String _formatHour(int hour) {
    if (hour == 0) return '12:00 AM';
    if (hour == 12) return '12:00 PM';
    if (hour > 12) return '${hour - 12}:00 PM';
    return '$hour:00 AM';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: HimomTheme.backgroundLight,
      appBar: AppBar(
        backgroundColor: HimomTheme.backgroundWhite,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: HimomTheme.textPrimary),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text('Safe Zone', style: HimomTheme.headingSmall),
        centerTitle: true,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Enable/Disable Toggle
                  _buildToggleCard(),

                  const SizedBox(height: 20),

                  // Home Location
                  _buildHomeLocationCard(),

                  const SizedBox(height: 20),

                  // Radius Setting
                  _buildRadiusCard(),

                  const SizedBox(height: 20),

                  // Time Window
                  _buildTimeWindowCard(),

                  const SizedBox(height: 32),


                ],
              ),
            ),
    );
  }

  Widget _buildToggleCard() {
    final effectiveEnabled = _isServiceRunning && _settings.isEnabled;
    
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: HimomTheme.cardDecoration,
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: effectiveEnabled
                  ? HimomTheme.secondaryGreenLight
                  : HimomTheme.backgroundLight,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.shield,
              size: 28,
              color: effectiveEnabled
                  ? HimomTheme.secondaryGreen
                  : HimomTheme.statusInactive,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Safe Zone Monitoring', style: HimomTheme.bodyLarge),
                const SizedBox(height: 4),
                Text(
                  !_isServiceRunning 
                      ? 'Protection service is stopped'
                      : (effectiveEnabled
                          ? 'Alert when leaving safe zone'
                          : 'Monitoring disabled'),
                  style: HimomTheme.statusText,
                ),
              ],
            ),
          ),
          Switch(
            value: effectiveEnabled,
            activeColor: HimomTheme.secondaryGreen,
            onChanged: _isServiceRunning 
                ? (value) async {
                    setState(() {
                      _settings = _settings.copyWith(isEnabled: value);
                    });
                    await _settings.save();
                  }
                : null, // Disable interactions when service is off
          ),
        ],
      ),
    );
  }

  Widget _buildHomeLocationCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: HimomTheme.cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.home, color: HimomTheme.primaryBlue, size: 24),
              const SizedBox(width: 8),
              Text('Home Location', style: HimomTheme.bodyLarge),
            ],
          ),
          const SizedBox(height: 12),
          if (_settings.hasHomeLocation)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: HimomTheme.backgroundLight,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(Icons.location_on, color: HimomTheme.secondaryGreen, size: 20),
                  const SizedBox(width: 8),
                  Text(
                    '${_settings.homeLatitude!.toStringAsFixed(5)}, ${_settings.homeLongitude!.toStringAsFixed(5)}',
                    style: HimomTheme.bodyMedium,
                  ),
                ],
              ),
            )
          else
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: HimomTheme.statusWarning.withAlpha(25),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(Icons.warning_amber, color: HimomTheme.statusWarning, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'No home location set. Tap the button below to set it.',
                      style: HimomTheme.bodyMedium.copyWith(color: HimomTheme.statusWarning),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _isGettingLocation ? null : _setCurrentLocation,
              icon: _isGettingLocation
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.my_location),
              label: Text(
                _isGettingLocation
                    ? 'Getting Location...'
                    : _settings.hasHomeLocation
                        ? 'Update Current Location'
                        : 'Set Current Location as Home',
                style: HimomTheme.bodyMedium.copyWith(color: HimomTheme.primaryBlue),
              ),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
                side: BorderSide(color: HimomTheme.primaryBlue),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRadiusCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: HimomTheme.cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.radar, color: HimomTheme.primaryBlue, size: 24),
              const SizedBox(width: 8),
              Text('Safe Zone Radius', style: HimomTheme.bodyLarge),
            ],
          ),
          const SizedBox(height: 8),
          Center(
            child: Text(
              '${_settings.radiusFeet.toStringAsFixed(0)} ft',
              style: HimomTheme.headingMedium.copyWith(
                color: HimomTheme.primaryBlue,
              ),
            ),
          ),
          Slider(
            value: _settings.radiusFeet,
            min: 100,
            max: 2000,
            divisions: 19,
            activeColor: HimomTheme.primaryBlue,
            label: '${_settings.radiusFeet.toStringAsFixed(0)} ft',
            onChanged: (value) {
              setState(() {
                _settings = _settings.copyWith(radiusFeet: value);
              });
            },
            onChangeEnd: (value) async {
              await _settings.save();
            },
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('100 ft', style: HimomTheme.statusText),
              Text('2,000 ft', style: HimomTheme.statusText),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTimeWindowCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: HimomTheme.cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.schedule, color: HimomTheme.primaryBlue, size: 24),
              const SizedBox(width: 8),
              Text('Monitoring Hours', style: HimomTheme.bodyLarge),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Alert only during these hours',
            style: HimomTheme.statusText,
          ),
          const SizedBox(height: 16),

          // Start Time
          _buildTimePicker(
            label: 'Start',
            hour: _settings.monitorStartHour,
            onChanged: (hour) async {
              setState(() {
                _settings = _settings.copyWith(monitorStartHour: hour);
              });
              await _settings.save();
            },
          ),
          const SizedBox(height: 12),

          // End Time
          _buildTimePicker(
            label: 'End',
            hour: _settings.monitorEndHour,
            onChanged: (hour) async {
              setState(() {
                _settings = _settings.copyWith(monitorEndHour: hour);
              });
              await _settings.save();
            },
          ),

          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: HimomTheme.primaryBlueLight.withAlpha(77),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(Icons.info_outline, color: HimomTheme.primaryBlue, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _settings.monitorStartHour > _settings.monitorEndHour
                        ? 'Monitoring overnight: ${_formatHour(_settings.monitorStartHour)} → ${_formatHour(_settings.monitorEndHour)}'
                        : 'Monitoring: ${_formatHour(_settings.monitorStartHour)} → ${_formatHour(_settings.monitorEndHour)}',
                    style: HimomTheme.bodyMedium.copyWith(
                      color: HimomTheme.primaryBlueDark,
                      fontSize: 14,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTimePicker({
    required String label,
    required int hour,
    required ValueChanged<int> onChanged,
  }) {
    return Row(
      children: [
        SizedBox(
          width: 48,
          child: Text(label, style: HimomTheme.bodyMedium),
        ),
        Expanded(
          child: GestureDetector(
            onTap: () async {
              final time = await showTimePicker(
                context: context,
                initialTime: TimeOfDay(hour: hour, minute: 0),
                builder: (context, child) {
                  return MediaQuery(
                    data: MediaQuery.of(context).copyWith(
                      alwaysUse24HourFormat: false,
                    ),
                    child: child!,
                  );
                },
              );
              if (time != null) {
                onChanged(time.hour);
              }
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: HimomTheme.backgroundLight,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: HimomTheme.statusInactive.withAlpha(77)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _formatHour(hour),
                    style: HimomTheme.bodyLarge,
                  ),
                  Icon(Icons.access_time, color: HimomTheme.primaryBlue, size: 20),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
