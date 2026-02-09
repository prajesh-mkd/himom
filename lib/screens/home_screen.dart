import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_background_service/flutter_background_service.dart';

import '../theme/himom_theme.dart';
import '../services/himom_service.dart';
import '../services/alert_store.dart';
import '../models/geofence_settings.dart';
import '../widgets/pulse_indicator.dart';
import 'status_screen.dart';
import 'safe_zone_screen.dart';
import 'inactivity_settings_screen.dart';
import 'monitored_sounds_screen.dart';
import '../services/inactivity_service.dart';

/// HomeScreen - Simplified protection dashboard
/// 
/// Shows:
/// - Start/Stop protection button
/// - 3 protection type cards (Sound, Safe Zone, Inactivity)
/// - Recent alert history
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _isServiceRunning = false;
  bool _isToggling = false;
  List<Map<String, dynamic>> _alerts = [];
  GeofenceSettings _geofenceSettings = const GeofenceSettings();
  int _inactivityThreshold = 24;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _loadState();
    // Refresh state periodically
    _refreshTimer = Timer.periodic(const Duration(seconds: 10), (_) => _loadState());
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadState() async {
    _isServiceRunning = await HimomService.isRunning();
    _alerts = await AlertStore.getAlerts();
    _geofenceSettings = await GeofenceSettings.load();
    _inactivityThreshold = await InactivityService.getThresholdHours();
    
    if (mounted) setState(() {});
  }

  Future<void> _toggleService() async {
    setState(() => _isToggling = true);
    
    if (_isServiceRunning) {
      await HimomService.stopService();
    } else {
      await HimomService.startService();
    }
    
    // Wait for service state to settle
    await Future.delayed(const Duration(milliseconds: 500));
    _isServiceRunning = await HimomService.isRunning();
    
    if (mounted) {
      setState(() => _isToggling = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: HimomTheme.backgroundLight,
      appBar: AppBar(
        title: Text('Himom', style: HimomTheme.headingMedium),
        centerTitle: true,
        backgroundColor: HimomTheme.backgroundWhite,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.settings, size: 28),
            color: HimomTheme.textSecondary,
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const StatusScreen()),
              );
              _loadState();
            },
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Big Start/Stop Button
              _buildProtectionToggle(),
              
              const SizedBox(height: 24),
              
              // Protection Cards
              Text('Protection', style: HimomTheme.headingSmall),
              const SizedBox(height: 12),
              _buildSoundDetectionCard(),
              const SizedBox(height: 12),
              _buildSafeZoneCard(),
              const SizedBox(height: 12),
              _buildInactivityCard(),
              
              const SizedBox(height: 24),
              
              // Recent Alerts
              if (_alerts.isNotEmpty) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Recent Alerts', style: HimomTheme.headingSmall),
                    if (_alerts.length > 3)
                      TextButton(
                        onPressed: () {
                          // Could navigate to full alert list
                        },
                        child: Text(
                          'See All (${_alerts.length})',
                          style: HimomTheme.bodyMedium.copyWith(color: HimomTheme.primaryBlue),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                ..._alerts.take(5).map((alert) => _buildAlertTile(alert)),
              ],
              // --- DEMO MODE BUTTON ---
              Center(
                child: TextButton.icon(
                  onPressed: () => _showDemoValues(context),
                  icon: const Icon(Icons.psychology, color: HimomTheme.primaryBlue, size: 28),
                  label: Text('Demo Mode', style: HimomTheme.headingSmall.copyWith(color: HimomTheme.primaryBlue, fontSize: 18)),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                    backgroundColor: HimomTheme.primaryBlue.withOpacity(0.1),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
                  ),
                ),
              ),
              const SizedBox(height: 100),
            ],
          ),
        ),
      ),
    );
  }

  void _showDemoValues(BuildContext context) {
    if (!_isServiceRunning) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('⚠️ Please start protection first to run demos!'),
          backgroundColor: HimomTheme.statusWarning,
        ),
      );
      return;
    }

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Container(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.psychology, size: 32, color: HimomTheme.primaryBlue),
                const SizedBox(width: 12),
                Text('Test Emergency Scenarios', style: HimomTheme.headingSmall),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Simulate real-world events to verify alerts.',
              style: HimomTheme.bodyMedium,
            ),
            const SizedBox(height: 24),
            
            _buildDemoOption(
              icon: Icons.mic,
              title: 'Simulate Distress Sound',
              subtitle: 'Triggers AI verbal check-in ("Are you okay?")',
              color: HimomTheme.statusCritical,
              onTap: () {
                Navigator.pop(ctx);
                FlutterBackgroundService().invoke('simulateDistress');
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Simulating distress... Listen for "Are you okay?"')),
                );
              },
            ),
            
            const SizedBox(height: 16),
            
            _buildDemoOption(
              icon: Icons.location_off,
              title: 'Simulate Safe Zone Exit',
              subtitle: 'Triggers instant "Left Safe Zone" SMS alert',
              color: HimomTheme.secondaryGreen,
              onTap: () {
                Navigator.pop(ctx);
                FlutterBackgroundService().invoke('simulateGeofence');
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Simulating GPS breach... SMS sent!')),
                );
              },
            ),

            const SizedBox(height: 16),
            
            _buildDemoOption(
              icon: Icons.hourglass_empty,
              title: 'Simulate 24h Inactivity',
              subtitle: 'Triggers instant "No Movement" SMS alert',
              color: HimomTheme.statusWarning,
              onTap: () {
                Navigator.pop(ctx);
                FlutterBackgroundService().invoke('simulateInactivity');
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Simulating inactivity... SMS sent!')),
                );
              },
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildDemoOption({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withOpacity(0.3)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: color, size: 24),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: HimomTheme.bodyLarge.copyWith(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Text(subtitle, style: HimomTheme.statusText.copyWith(fontSize: 13)),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: color),
          ],
        ),
      ),
    );
  }

  Widget _buildProtectionToggle() {
    return GestureDetector(
      onTap: _isToggling ? null : _toggleService,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        width: double.infinity,
        padding: const EdgeInsets.all(28),
        decoration: _isServiceRunning
            ? HimomTheme.statusCardActive
            : HimomTheme.statusCardInactive,
        child: Column(
          children: [
            Row(
              children: [
                PulseIndicator(isActive: _isServiceRunning, size: 56),
                const SizedBox(width: 20),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _isServiceRunning ? 'Protection Active' : 'Protection Off',
                        style: HimomTheme.headingSmall,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _isServiceRunning
                            ? 'Listening and monitoring 24/7'
                            : 'Tap to start protection',
                        style: HimomTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            
            const SizedBox(height: 20),
            
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: (_isServiceRunning
                    ? HimomTheme.dangerButton
                    : HimomTheme.secondaryButton
                ).copyWith(
                  minimumSize: const WidgetStatePropertyAll(Size(double.infinity, 56)),
                ),
                onPressed: _isToggling ? null : _toggleService,
                child: _isToggling
                    ? const SizedBox(
                        height: 24, width: 24,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(_isServiceRunning ? Icons.stop : Icons.play_arrow, size: 28),
                          const SizedBox(width: 12),
                          Text(
                            _isServiceRunning ? 'Stop Protection' : 'Start Protection',
                            style: HimomTheme.buttonText,
                          ),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSoundDetectionCard() {
    return Container(
      decoration: HimomTheme.cardDecoration,
      clipBehavior: Clip.antiAlias, // For ripple effect
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const MonitoredSoundsScreen()),
            );
          },
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: HimomTheme.primaryBlue.withOpacity(0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.mic, size: 28, color: HimomTheme.primaryBlue),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Sound Detection', style: HimomTheme.bodyLarge),
                      const SizedBox(height: 4),
                      Text(
                        'Detects distress sounds',
                        style: HimomTheme.statusText,
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right, color: Colors.grey), // Optional: Add chevron? Or just status badge?
                // keeping status badge instead of chevron as per previous design, but maybe chevron is better for "clickable" affordance?
                // The user only asked to "remove those icons" (info/edit).
                // Let's keep StatusBadge.
                const SizedBox(width: 8),
                StatusBadge(
                  isActive: _isServiceRunning,
                  label: _isServiceRunning ? 'ON' : 'OFF',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSafeZoneCard() {
    final isEnabled = _geofenceSettings.isEnabled && _geofenceSettings.hasHomeLocation;
    
    return Container(
      decoration: HimomTheme.cardDecoration,
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () async {
            await Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SafeZoneScreen()),
            );
            _loadState();
          },
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: HimomTheme.secondaryGreen.withOpacity(0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.location_on, size: 28, color: HimomTheme.secondaryGreen),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Safe Zone', style: HimomTheme.bodyLarge),
                      const SizedBox(height: 4),
                      Text(
                        isEnabled
                            ? '${_geofenceSettings.radiusFeet.toStringAsFixed(0)} ft radius'
                            : 'Not Configured',
                        style: HimomTheme.statusText,
                      ),
                    ],
                  ),
                ),
                StatusBadge(
                  isActive: _isServiceRunning && isEnabled,
                  label: (_isServiceRunning && isEnabled) ? 'ON' : 'OFF',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInactivityCard() {
    return Container(
      decoration: HimomTheme.cardDecoration,
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () async {
            await Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const InactivitySettingsScreen()),
            );
            _loadState();
          },
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: HimomTheme.statusWarning.withOpacity(0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.phone_android, size: 28, color: HimomTheme.statusWarning),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Inactivity Monitor', style: HimomTheme.bodyLarge),
                      const SizedBox(height: 4),
                      Text(
                        'Alerts if no movement for ${_inactivityThreshold}h',
                        style: HimomTheme.statusText,
                      ),
                    ],
                  ),
                ),
                StatusBadge(
                  isActive: _isServiceRunning,
                  label: _isServiceRunning ? 'ON' : 'OFF',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAlertTile(Map<String, dynamic> alert) {
    final type = alert['type'] as String? ?? 'AUDIO';
    final message = alert['message'] as String? ?? '';
    final timestamp = alert['timestamp'] as String? ?? '';
    final status = alert['status'] as String? ?? 'OPEN';
    final isOpen = status == 'OPEN';
    
    IconData icon;
    Color color;
    switch (type) {
      case 'GEOFENCE':
        icon = Icons.location_off;
        color = HimomTheme.secondaryGreen;
        break;
      case 'INACTIVITY':
        icon = Icons.phone_android;
        color = HimomTheme.statusWarning;
        break;
      default:
        icon = Icons.mic;
        color = HimomTheme.statusCritical;
    }
    
    String timeAgo = '';
    try {
      final dt = DateTime.parse(timestamp);
      final diff = DateTime.now().difference(dt);
      if (diff.inMinutes < 60) {
        timeAgo = '${diff.inMinutes}m ago';
      } else if (diff.inHours < 24) {
        timeAgo = '${diff.inHours}h ago';
      } else {
        timeAgo = '${diff.inDays}d ago';
      }
    } catch (_) {}
    
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: HimomTheme.backgroundWhite,
        borderRadius: BorderRadius.circular(16),
        border: isOpen
            ? Border.all(color: color.withOpacity(0.3), width: 1.5)
            : null,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 20, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  message,
                  style: HimomTheme.bodyMedium.copyWith(
                    fontSize: 14,
                    color: HimomTheme.textPrimary,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(timeAgo, style: HimomTheme.statusText.copyWith(fontSize: 12)),
              ],
            ),
          ),
          if (isOpen)
            IconButton(
              icon: Icon(Icons.check_circle_outline, color: color),
              onPressed: () async {
                await AlertStore.resolveAlert(alert['id']!);
                _loadState();
              },
            ),
        ],
      ),
    );
  }
}
