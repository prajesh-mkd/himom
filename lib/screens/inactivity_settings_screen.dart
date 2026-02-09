import 'package:flutter/material.dart';
import '../services/inactivity_service.dart';
import '../services/himom_service.dart'; // Add HimomService import
import '../theme/himom_theme.dart';
import 'dart:async';

class InactivitySettingsScreen extends StatefulWidget {
  const InactivitySettingsScreen({super.key});

  @override
  State<InactivitySettingsScreen> createState() => _InactivitySettingsScreenState();
}

class _InactivitySettingsScreenState extends State<InactivitySettingsScreen> {
  int _thresholdHours = 24;
  bool _isEnabled = true;
  bool _isLoading = true;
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
    final hours = await InactivityService.getThresholdHours();
    final enabled = await InactivityService.isEnabled();
    if (mounted) {
      setState(() {
        _thresholdHours = hours;
        _isEnabled = enabled;
        _isLoading = false;
      });
    }
  }

  Future<void> _toggleInactivity(bool value) async {
    setState(() => _isEnabled = value);
    // Use HimomService to ensure running service is updated
    await HimomService.setInactivityEnabled(value);
  }



  @override
  Widget build(BuildContext context) {
    final effectiveEnabled = _isServiceRunning && _isEnabled;

    return Scaffold(
      backgroundColor: HimomTheme.backgroundWhite,
      appBar: AppBar(
        title: Text('Inactivity Monitor', style: HimomTheme.headingSmall),
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: HimomTheme.textPrimary),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Padding(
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
                      title: Text('Inactivity Monitor', style: HimomTheme.headingSmall),
                      subtitle: Text(
                        !_isServiceRunning
                            ? 'Protection service is stopped'
                            : (effectiveEnabled ? 'Enabled' : 'Disabled'),
                        style: HimomTheme.statusText,
                      ),
                      value: effectiveEnabled,
                      onChanged: _isServiceRunning ? _toggleInactivity : null,
                      activeColor: HimomTheme.statusWarning,
                    ),
                  ),

                  const SizedBox(height: 32),

                  Opacity(
                    opacity: effectiveEnabled ? 1.0 : 0.5,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [

                        const SizedBox(height: 12),
                        Text(
                          'Alerts if no movement is detected for a specified duration.',
                        ),
                        const SizedBox(height: 24),
                        
                        _buildOption(12, '12 Hours'),
                        const SizedBox(height: 16),
                        _buildOption(24, '24 Hours (Default)'),
                        const SizedBox(height: 16),
                        _buildOption(48, '48 Hours'),
                      ],
                    ),
                  ),
                  

                ],
              ),
            ),
    );
  }

  Widget _buildOption(int value, String label) {
    final isSelected = _thresholdHours == value;
    final effectiveEnabled = _isServiceRunning && _isEnabled;
    
    return InkWell(
      onTap: effectiveEnabled ? () async {
        setState(() => _thresholdHours = value);
        await InactivityService.setThresholdHours(value);
      } : null,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: isSelected ? HimomTheme.primaryBlue.withOpacity(0.1) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? HimomTheme.primaryBlue : Colors.grey.shade300,
            width: 2,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: isSelected ? HimomTheme.primaryBlue : Colors.grey.shade400,
                  width: 2,
                ),
              ),
              child: Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isSelected ? HimomTheme.primaryBlue : Colors.transparent,
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: HimomTheme.bodyLarge.copyWith(
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                      color: isSelected ? HimomTheme.primaryBlue : HimomTheme.textPrimary,
                    ),
                  ),

                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
