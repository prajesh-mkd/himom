import 'package:flutter/material.dart';
import '../theme/himom_theme.dart';
import '../services/himom_service.dart';
import 'dart:async';

class MonitoredSoundsScreen extends StatefulWidget {
  const MonitoredSoundsScreen({super.key});

  @override
  State<MonitoredSoundsScreen> createState() => _MonitoredSoundsScreenState();
}

class _MonitoredSoundsScreenState extends State<MonitoredSoundsScreen> {
  bool _isAudioEnabled = true;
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
    final enabled = await HimomService.isAudioEnabled();
    if (mounted) {
      setState(() => _isAudioEnabled = enabled);
    }
  }

  Future<void> _toggleAudio(bool value) async {
    setState(() => _isAudioEnabled = value);
    await HimomService.setAudioEnabled(value);
  }

  @override
  Widget build(BuildContext context) {
    // If service is off, effectively disabled
    final effectiveEnabled = _isServiceRunning && _isAudioEnabled;

    return Scaffold(
      backgroundColor: HimomTheme.backgroundWhite,
      appBar: AppBar(
        title: Text('Monitored Sounds', style: HimomTheme.headingSmall),
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: HimomTheme.textPrimary),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Toggle Switch
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.05),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('Sound Detection', style: HimomTheme.headingSmall),
                subtitle: Text(
                  !_isServiceRunning
                      ? 'Protection service is stopped'
                      : (effectiveEnabled ? 'Enabled' : 'Disabled'),
                  style: HimomTheme.statusText,
                ),
                value: effectiveEnabled,
                onChanged: _isServiceRunning ? _toggleAudio : null,
                activeColor: HimomTheme.primaryBlue,
              ),
            ),
            
            const SizedBox(height: 24),
            
            Text(
              'Himom uses on-device AI to detect specific distress sounds. Audio is only sent to the cloud for further qualification if a potential emergency is detected.',
              style: HimomTheme.bodyMedium,
            ),
            const SizedBox(height: 32),
            
            Opacity(
              opacity: effectiveEnabled ? 1.0 : 0.5,
              child: Column(
                children: [
                  _buildCategory(
                    'Vocals',
                    Icons.record_voice_over,
                    ['Scream', 'Shout', 'Yell', 'Crying/Sobbing', 'Whimper'],
                    HimomTheme.primaryBlue,
                  ),
                  const SizedBox(height: 20),
                  
                  _buildCategory(
                    'Impacts',
                    Icons.warning_amber,
                    ['Thud', 'Crash', 'Smash', 'Glass Shatter', 'Bang', 'Breaking'],
                    HimomTheme.secondaryGreen,
                  ),
                  const SizedBox(height: 20),
                  
                  _buildCategory(
                    'Danger',
                    Icons.local_police,
                    ['Explosion', 'Gunshot', 'Slap/Smack'],
                    HimomTheme.statusCritical,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategory(String title, IconData icon, List<String> items, Color color) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: color, size: 20),
              ),
              const SizedBox(width: 12),
              Text(title, style: HimomTheme.headingSmall),
            ],
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: items.map((item) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.grey.shade50,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Text(
                item,
                style: TextStyle(
                  color: Colors.grey.shade800,
                  fontWeight: FontWeight.w500,
                ),
              ),
            )).toList(),
          ),
        ],
      ),
    );
  }
}
