import 'dart:async';
import 'package:flutter/material.dart';

import 'package:flutter/services.dart';
import 'package:intl_phone_field/intl_phone_field.dart';
import 'package:intl_phone_field/country_picker_dialog.dart';
import 'package:permission_handler/permission_handler.dart';

import '../theme/himom_theme.dart';

import '../services/permission_service.dart';
import '../services/sms_alert_service.dart';


/// StatusScreen - Settings, permissions, and emergency contacts
class StatusScreen extends StatefulWidget {
  const StatusScreen({super.key});

  @override
  State<StatusScreen> createState() => _StatusScreenState();
}

class _StatusScreenState extends State<StatusScreen> {

  bool _hasPermissions = false;
  bool _isLoading = true;
  
  // Permission statuses
  bool _hasMicrophone = false;
  bool _hasNotification = false;
  bool _hasBatteryOptimization = false;
  
  // Emergency contacts
  List<String> _contacts = [];
  final _editContact1 = TextEditingController();
  final _editContact2 = TextEditingController();
  final _editContact3 = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadStatus();
  }

  @override
  void dispose() {
    _editContact1.dispose();
    _editContact2.dispose();
    _editContact3.dispose();
    super.dispose();
  }

  Future<void> _loadStatus() async {

    _hasPermissions = await PermissionService.hasAllPermissions();
    _contacts = await SmsAlertService.getContacts();
    
    final micStatus = await PermissionService.checkMicrophone();
    final notifStatus = await PermissionService.checkNotification();
    final batteryStatus = await PermissionService.checkBatteryOptimization();
    
    _hasMicrophone = micStatus == PermissionStatus.granted;
    _hasNotification = notifStatus == PermissionStatus.granted;
    _hasBatteryOptimization = batteryStatus == PermissionStatus.granted;
    
    if (mounted) {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        backgroundColor: HimomTheme.backgroundLight,
        appBar: AppBar(
          title: Text('Settings', style: HimomTheme.headingMedium),
          backgroundColor: HimomTheme.backgroundWhite,
        ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      backgroundColor: HimomTheme.backgroundLight,
      appBar: AppBar(
        title: Text('Settings', style: HimomTheme.headingMedium),
        centerTitle: true,
        backgroundColor: HimomTheme.backgroundWhite,
        elevation: 0,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [

              
              // Emergency Contacts
              _buildContactsCard(),
              
              const SizedBox(height: 24),
              
              // Permissions Section
              _buildPermissionsCard(),
              
              const SizedBox(height: 24),
              
              // About Section
              _buildAboutCard(),
            ],
          ),
        ),
      ),
    );
  }



  Widget _buildContactsCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: HimomTheme.cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Emergency Contacts', style: HimomTheme.headingSmall),
              IconButton(
                icon: Icon(Icons.edit, color: HimomTheme.primaryBlue),
                onPressed: _showEditContactsDialog,
              ),
            ],
          ),
          const SizedBox(height: 12),
          
          if (_contacts.isEmpty)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: HimomTheme.statusWarning.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(Icons.warning_amber, color: HimomTheme.statusWarning),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'No emergency contacts set. Tap edit to add.',
                      style: HimomTheme.bodyMedium.copyWith(color: HimomTheme.statusWarning),
                    ),
                  ),
                ],
              ),
            )
          else
            ...List.generate(_contacts.length, (i) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: HimomTheme.secondaryGreenLight,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(Icons.person, size: 20, color: HimomTheme.secondaryGreen),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      _contacts[i],
                      style: HimomTheme.bodyLarge,
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  void _showEditContactsDialog() {
    // Initialize temporary storage for editing
    String p1 = _contacts.isNotEmpty ? _contacts[0] : '';
    String p2 = _contacts.length > 1 ? _contacts[1] : '';
    String p3 = _contacts.length > 2 ? _contacts[2] : '';
    
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Edit Emergency Contacts', style: HimomTheme.headingSmall),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildDialogPhoneField(
                label: 'Contact 1',
                initialValue: p1,
                onChanged: (phone) => p1 = phone.completeNumber,
              ),
              const SizedBox(height: 12),
              _buildDialogPhoneField(
                label: 'Contact 2',
                initialValue: p2,
                onChanged: (phone) => p2 = phone.completeNumber,
              ),
              const SizedBox(height: 12),
              _buildDialogPhoneField(
                label: 'Contact 3',
                initialValue: p3,
                onChanged: (phone) => p3 = phone.completeNumber,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: HimomTheme.primaryBlue,
            ),
            onPressed: () async {
              final contacts = [p1, p2, p3].where((c) => c.isNotEmpty).toList();
              
              await SmsAlertService.saveContacts(contacts);
              setState(() => _contacts = contacts);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Save', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Widget _buildDialogPhoneField({
    required String label,
    required String initialValue,
    required Function(dynamic) onChanged,
  }) {
    return IntlPhoneField(
      initialValue: initialValue,
      onChanged: onChanged,
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
        border: OutlineInputBorder(),
      ),
      initialCountryCode: 'US', // Default if no +Code detected
      dropdownIconPosition: IconPosition.trailing,
      flagsButtonPadding: const EdgeInsets.only(left: 10),
      pickerDialogStyle: PickerDialogStyle(
        backgroundColor: Colors.white,
        countryCodeStyle: const TextStyle(fontSize: 16),
        countryNameStyle: const TextStyle(fontSize: 16),
        searchFieldInputDecoration: InputDecoration(
          hintText: 'Search country',
          prefixIcon: const Icon(Icons.search),
          suffixIcon: TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text('Close', style: TextStyle(color: HimomTheme.primaryBlue)),
          ),
        ),
      ),
    );
  }

  Widget _buildPermissionsCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: HimomTheme.cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Permissions', style: HimomTheme.headingSmall),
          const SizedBox(height: 16),
          
          _buildPermissionRow(
            icon: Icons.mic,
            label: 'Microphone',
            isGranted: _hasMicrophone,
            onTap: () async {
              await PermissionService.requestMicrophone();
              _loadStatus();
            },
          ),
          
          const SizedBox(height: 12),
          
          _buildPermissionRow(
            icon: Icons.notifications,
            label: 'Notifications',
            isGranted: _hasNotification,
            onTap: () async {
              await PermissionService.requestNotification();
              _loadStatus();
            },
          ),
          
          const SizedBox(height: 12),
          
          _buildPermissionRow(
            icon: Icons.battery_charging_full,
            label: 'Background Activity',
            isGranted: _hasBatteryOptimization,
            onTap: () async {
              // Try direct request first (System Dialog)
              final status = await PermissionService.requestBatteryOptimization();
              if (status.isGranted) {
                _loadStatus();
                return;
              }
              
              // If denied or system dialog doesn't appear, show manual guide
              if (context.mounted) {
                await PermissionService.showBatteryOptimizationGuide(context);
                _loadStatus();
              }
            },
          ),
          
          if (!_hasPermissions) ...[
            const SizedBox(height: 16),
            // "Grant All" button removed as per request.
            // Individual "Enable" buttons are now shown in the rows.
          ],
        ],
      ),
    );
  }

  Widget _buildPermissionRow({
    required IconData icon,
    required String label,
    required bool isGranted,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: isGranted ? null : onTap,
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: (isGranted ? HimomTheme.statusActive : HimomTheme.statusWarning)
                  .withOpacity(0.15),
              shape: BoxShape.circle,
            ),
            child: Icon(
              icon,
              size: 20,
              color: isGranted ? HimomTheme.statusActive : HimomTheme.statusWarning,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Text(label, style: HimomTheme.bodyLarge),
          ),
          if (isGranted)
            Icon(
              Icons.check_circle,
              color: HimomTheme.statusActive,
            )
          else
            SizedBox(
              height: 36,
              child: ElevatedButton(
                onPressed: onTap,
                style: ElevatedButton.styleFrom(
                  backgroundColor: HimomTheme.statusCritical,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  minimumSize: const Size(0, 36),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                  elevation: 0,
                ),
                child: const Text(
                  'Enable',
                  style: TextStyle(
                    color: Colors.white, 
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildAboutCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: HimomTheme.cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('About Himom', style: HimomTheme.headingSmall),
          const SizedBox(height: 16),
          
          Text(
            'Himom is an ambient safety companion designed to look out for you. It monitors for potential emergencies and alerts your loved ones.',
            style: HimomTheme.bodyMedium,
          ),
          const SizedBox(height: 16),
          
          _buildInfoRow('Version', '1.0.0'),
          const SizedBox(height: 8),
          _buildInfoRow('Edge AI', 'YAMNet (TensorFlow Lite)'),
          const SizedBox(height: 8),
          _buildInfoRow('Cloud AI', 'Gemini 3.0 Flash'),
          const SizedBox(height: 8),
          _buildInfoRow('Alerts', 'SMS Text Messages'),
        ],
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: HimomTheme.bodyMedium),
        Text(
          value,
          style: HimomTheme.bodyLarge.copyWith(fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}
