import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intl_phone_field/intl_phone_field.dart';
import 'package:intl_phone_field/country_picker_dialog.dart';

import '../models/geofence_settings.dart';
import '../services/permission_service.dart';
import '../services/sms_alert_service.dart';
import '../theme/himom_theme.dart';
import 'home_screen.dart';

/// SetupScreen - 3-step guided setup wizard
/// 
/// Step 1: Grant Permissions
/// Step 2: Set Home Location (skippable)
/// Step 3: Add Emergency Contacts
class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key});

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> with WidgetsBindingObserver {
  final PageController _pageController = PageController();
  int _currentStep = 0;
  static const int _totalSteps = 3;
  
  // Step 1: Permissions
  PermissionStatus _micStatus = PermissionStatus.denied;
  PermissionStatus _notifStatus = PermissionStatus.denied;
  PermissionStatus _batteryStatus = PermissionStatus.denied;
  // Step 2: Location
  bool _isGettingLocation = false;
  bool _locationSet = false;
  double _latitude = 0;
  double _longitude = 0;
  double _radiusFeet = 500;
  LocationPermission _locationPermission = LocationPermission.denied; // Add this
  
  // Step 3: Contacts
  final _contact1Controller = TextEditingController();
  final _contact2Controller = TextEditingController();
  final _contact3Controller = TextEditingController();
  
  // Focus Nodes for SMS permission trigger
  final FocusNode _contact1Focus = FocusNode();
  final FocusNode _contact2Focus = FocusNode();
  final FocusNode _contact3Focus = FocusNode();
  
  String _phone1 = '';
  String _phone2 = '';
  String _phone3 = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkPermissions();
    
    // Add focus listeners
    _contact1Focus.addListener(() => _onFocusChange(_contact1Focus));
    _contact2Focus.addListener(() => _onFocusChange(_contact2Focus));
    _contact3Focus.addListener(() => _onFocusChange(_contact3Focus));
  }


  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Re-check permissions when app comes to foreground
      _checkPermissions();
    }
  }

  Future<void> _checkPermissions() async {
    final mic = await PermissionService.checkMicrophone();
    final notif = await PermissionService.checkNotification();
    final battery = await PermissionService.checkBatteryOptimization();
    
    // Check location properly using Geolocator
    final location = await Geolocator.checkPermission();
    
    if (mounted) {
      setState(() {
        _micStatus = mic;
        _notifStatus = notif;
        _batteryStatus = battery;
        _locationPermission = location;
      });
      
      // If location granted, we can auto-fetch or at least unlock the button back to normal
      if (location == LocationPermission.whileInUse || location == LocationPermission.always) {
          // Maybe auto-fetch if user was stuck? No, let them press button.
      }
    }
  }

  // ... (keep dispose, nextStep, previousStep, completeSetup) ...
  
  // I need to be careful with the replacement range. The tool replaces ONE contiguous block.
  // The provided range is StartLine: 36, EndLine: 600. That's huge. 
  // I should narrow it down or I have to provide A LOT of code which is error prone.
  
  // Let's modify _setCurrentLocation first. That's safer.
  // And _buildLocationStep.
  
  // New strategy: Multiple smaller edits.
  // 1. Add variable and update _checkPermissions (Lines 36-65) - wait, line numbers shifted.
  Future<void> _completeSetup() async {
    // Save emergency contacts
    // Save emergency contacts (Use full E.164 format fromintl_phone_field)
    final contacts = [
      _phone1.isNotEmpty ? _phone1 : '',
      _phone2.isNotEmpty ? _phone2 : '',
      _phone3.isNotEmpty ? _phone3 : '',
    ].where((c) => c.isNotEmpty).toList();
    
    if (contacts.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Please add at least one emergency contact'),
          backgroundColor: HimomTheme.statusCritical,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
      return;
    }
    
    await SmsAlertService.saveContacts(contacts);
    
    // Mark setup complete
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('setup_complete', true);
    
    if (mounted) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const HomeScreen()),
      );
    }
  }

  // Track which fields have been blurred to enable validation
  final Set<FocusNode> _blurredNodes = {};

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pageController.dispose();
    _contact1Controller.dispose();
    _contact2Controller.dispose();
    _contact3Controller.dispose();
    _contact1Focus.dispose();
    _contact2Focus.dispose();
    _contact3Focus.dispose();
    super.dispose();
  }
  
  void _onFocusChange(FocusNode node) async {
    if (node.hasFocus) {
      final status = await Permission.sms.status;
      if (!status.isGranted) {
        node.unfocus(); // Prevent typing until granted
        
        final result = await PermissionService.requestSms();
        if (result.isGranted) {
           node.requestFocus();
        } else {
           // If permanently denied, show dialog
           if (result.isPermanentlyDenied) {
              if (!mounted) return;
              _showSmsDeniedDialog(); 
           }
        }
      }
    } else {
      // Focus lost (blur) -> Enable validation
      if (!_blurredNodes.contains(node)) {
        setState(() {
          _blurredNodes.add(node);
        });
      }
    }
  }
  
  Future<void> _showSmsDeniedDialog() async {
    final bool openSettings = await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('SMS Permission Required', style: HimomTheme.headingMedium),
        content: const Text(
          'Himom needs SMS permission to send emergency alerts to your contacts. '
          'Please enable this permission in settings to continue.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Cancel', style: HimomTheme.statusText),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              'Open Settings', 
              style: TextStyle(color: HimomTheme.primaryBlue, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    ) ?? false;

    if (openSettings) {
      await PermissionService.openSettings();
    }
  }

  void _nextStep() async {
    if (_currentStep == 0) {
      // Step 1: Request CORE permissions (Mic, Notif, Battery)
      final results = await PermissionService.requestCorePermissions();
      
      if (mounted) {
        setState(() {
          _micStatus = results.microphone;
          _notifStatus = results.notification;
          _batteryStatus = results.batteryOptimization;
        });
      }

      // Check if critical permissions are granted (Mic, Notif, AND Battery Optimization)
      final coreGranted = results.microphone.isGranted && 
                          results.notification.isGranted && 
                          results.batteryOptimization.isGranted;
                          
      if (!coreGranted) {
         // User denied permissions. Stay on this screen.
         // UI will update to show "Enable" buttons if permanently denied.
         return; 
      }
    }

    if (_currentStep < _totalSteps - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  void _previousStep() {
    if (_currentStep > 0) {
      _pageController.previousPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: HimomTheme.backgroundLight,
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: Column(
          children: [
            // Header with step indicator
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
              child: Column(
                children: [
                  // Step dots
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(_totalSteps, (i) {
                      return Container(
                        margin: const EdgeInsets.symmetric(horizontal: 6),
                        width: i == _currentStep ? 32 : 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: i <= _currentStep
                              ? HimomTheme.primaryBlue
                              : HimomTheme.primaryBlueLight,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Step ${_currentStep + 1} of $_totalSteps',
                    style: HimomTheme.statusText,
                  ),
                ],
              ),
            ),
            
            // Page content
            Expanded(
              child: PageView(
                controller: _pageController,
                physics: const NeverScrollableScrollPhysics(),
                onPageChanged: (i) => setState(() => _currentStep = i),
                children: [
                  _buildPermissionsStep(),
                  _buildLocationStep(),
                  _buildContactsStep(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // STEP 1: Permissions
  // ==========================================
  Widget _buildPermissionsStep() {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          const Spacer(),
          
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: HimomTheme.primaryBlue.withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.security,
              size: 80,
              color: HimomTheme.primaryBlue,
            ),
          ),
          
          const SizedBox(height: 32),
          
          Text(
            'Welcome to\nHimom',
            style: HimomTheme.headingLarge,
            textAlign: TextAlign.center,
          ),
          
          const SizedBox(height: 16),
          
          Text(
            "Let's get your phone set up as a 24/7 safety guardian. We'll need a few things:",
            style: HimomTheme.bodyMedium,
            textAlign: TextAlign.center,
          ),
          
          const SizedBox(height: 24),
          
          // What we'll set up
          _buildPermissionItem(Icons.mic, 'Microphone', 'Listen for distress sounds', _micStatus),
          _buildPermissionItem(Icons.notifications, 'Notifications', 'Status updates & alerts', _notifStatus),
          _buildPermissionItem(Icons.battery_alert, 'Background Activity', '24/7 Monitoring', _batteryStatus),
          
          const SizedBox(height: 12),
          
          Text(
            "We'll ask for permissions as needed — no surprises.",
            style: HimomTheme.statusText.copyWith(fontStyle: FontStyle.italic),
            textAlign: TextAlign.center,
          ),
          
          const Spacer(),
          
          // Continue button
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              style: HimomTheme.primaryButton,
              onPressed: _nextStep,
              child: Text(
                "Let's Get Started",
                style: HimomTheme.buttonText,
              ),
            ),
          ),
          
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildPermissionItem(IconData icon, String title, String desc, PermissionStatus status) {
    final isPermanent = status.isPermanentlyDenied;
    final isGranted = status.isGranted;
    
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: isGranted ? Colors.green.withOpacity(0.1) : HimomTheme.primaryBlueLight,
              shape: BoxShape.circle,
            ),
            child: Icon(
              isGranted ? Icons.check : icon, 
              size: 20, 
              color: isGranted ? Colors.green : HimomTheme.primaryBlue
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: HimomTheme.bodyLarge.copyWith(fontSize: 16)),
                Text(desc, style: HimomTheme.statusText.copyWith(fontSize: 13)),
              ],
            ),
          ),
          if (isPermanent)
            _PulsingEnableButton(onPressed: () async {
              await PermissionService.openSettings();
              // Status will auto-update on resume via WidgetsBindingObserver
            }),
        ],
      ),
    );
  }

  // ==========================================
  // STEP 2: Home Location
  // ==========================================
  Widget _buildLocationStep() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: MediaQuery.of(context).size.height - 150,
        ),
        child: IntrinsicHeight(
          child: Column(
            children: [
              const SizedBox(height: 24),
              
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: HimomTheme.secondaryGreen.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.home,
                  size: 80,
                  color: HimomTheme.secondaryGreen,
                ),
              ),
              
              const SizedBox(height: 32),
              
              Text(
                'Set Your Home',
                style: HimomTheme.headingLarge,
                textAlign: TextAlign.center,
              ),
              
              const SizedBox(height: 12),
              
              Text(
                "We'll alert your family if you leave your safe zone during nighttime hours.",
                style: HimomTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),
              
              const SizedBox(height: 32),
              
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: _locationSet ? HimomTheme.secondaryButton : HimomTheme.secondaryButton, // Visual feedback?
                    onPressed: _isGettingLocation ? null : _setCurrentLocation,
                    icon: _isGettingLocation
                        ? const SizedBox(
                            height: 20, width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : Icon(_locationSet ? Icons.refresh : Icons.my_location, size: 24),
                    label: Text(
                      _isGettingLocation 
                          ? 'Getting Location...' 
                          : (_locationSet ? 'Update Location' : 'Use Current Location'),
                      style: HimomTheme.buttonText,
                    ),
                  ),
                ),

                if (_locationPermission == LocationPermission.deniedForever) ...[
                  const SizedBox(height: 16),
                  FractionallySizedBox(
                    widthFactor: 0.6,
                    child: _PulsingEnableButton(
                      onPressed: () async {
                        await Geolocator.openAppSettings();
                        // Status will auto-update on resume
                      },
                    ),
                  )
                ],

                if (_locationSet) ...[
                  const SizedBox(height: 24),
                  
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: HimomTheme.secondaryGreenLight,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.check_circle, color: HimomTheme.secondaryGreen),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Home location set!',
                            style: HimomTheme.bodyMedium.copyWith(
                              color: HimomTheme.secondaryGreenDark,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  
                  const SizedBox(height: 24),
                  
                  Text(
                    'Safe zone: ${_radiusFeet.toStringAsFixed(0)} ft',
                    style: HimomTheme.bodyLarge,
                  ),
                  Slider(
                    value: _radiusFeet,
                    min: 100,
                    max: 2000,
                    divisions: 19,
                    activeColor: HimomTheme.secondaryGreen,
                    label: '${_radiusFeet.toStringAsFixed(0)} ft',
                    onChanged: (v) => setState(() => _radiusFeet = v),
                  ),
                ],
              
              const Spacer(),
              
              const SizedBox(height: 24),
              
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: HimomTheme.outlineButton.copyWith(
                        minimumSize: const WidgetStatePropertyAll(Size(0, 56)),
                      ),
                      onPressed: _previousStep,
                      child: Text('Back', style: HimomTheme.buttonText.copyWith(color: HimomTheme.primaryBlue)),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      style: HimomTheme.primaryButton.copyWith(
                        minimumSize: const WidgetStatePropertyAll(Size(0, 56)),
                      ),
                      onPressed: () async {
                        if (_locationSet) {
                          final settings = GeofenceSettings(
                            isEnabled: true,
                            homeLatitude: _latitude,
                            homeLongitude: _longitude,
                            radiusFeet: _radiusFeet,
                          );
                          await settings.save();
                        }
                        _nextStep();
                      },
                      child: Text(
                        _locationSet ? 'Continue' : 'Skip for Now',
                        style: HimomTheme.buttonText,
                      ),
                    ),
                  ),
                ],
              ),
              
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _setCurrentLocation() async {
    setState(() => _isGettingLocation = true);
    
    try {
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

      LocationPermission permission = await Geolocator.checkPermission();
      
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        
        // Update state with new permission status
        setState(() => _locationPermission = permission);
        
        if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
          // Do NOT show SnackBar. The UI will update to show "Enable" button if needed.
          setState(() => _isGettingLocation = false);
          return;
        }
      } else if (permission == LocationPermission.deniedForever) {
          setState(() {
              _locationPermission = permission;
              _isGettingLocation = false;
          });
          return;
      }

      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );

      setState(() {
        _latitude = position.latitude;
        _longitude = position.longitude;
        _locationSet = true;
        _isGettingLocation = false;
        _locationPermission = LocationPermission.whileInUse; // Granted
      });
    } catch (e) {
      if (mounted) {
        // Keep error SnackBar for genuine errors (like timeouts), but maybe silent block is better?
        // User said "I aget some alert message which I do not want".
        // Let's just log it and fail silently to "Enable" button if it's a permission issue.
        // But for generic errors, we might still need it. Let's keep generic error but ensure permission ones are silent.
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $e'),
            backgroundColor: HimomTheme.statusCritical,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        );
      }
      setState(() => _isGettingLocation = false);
    }
  }

  // ==========================================
  // STEP 3: Emergency Contacts
  // ==========================================
  Widget _buildContactsStep() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: MediaQuery.of(context).size.height - 150,
        ),
        child: IntrinsicHeight(
          child: Column(
            children: [
              const SizedBox(height: 16),
              
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: HimomTheme.statusWarning.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.contact_phone,
                  size: 56,
                  color: HimomTheme.statusWarning,
                ),
              ),
              
              const SizedBox(height: 20),
              
              Text(
                'Emergency Contacts',
                style: HimomTheme.headingLarge,
                textAlign: TextAlign.center,
              ),
              
              const SizedBox(height: 8),
              
              Text(
                "Who gets the emergency texts?",
                style: HimomTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),
              
              const SizedBox(height: 24),
              
              _buildPhoneField(_contact1Controller, 'Contact 1 (Required)', _contact1Focus, (phone) => _phone1 = phone.completeNumber),
              const SizedBox(height: 12),
              _buildPhoneField(_contact2Controller, 'Contact 2 (optional)', _contact2Focus, (phone) => _phone2 = phone.completeNumber),
              const SizedBox(height: 12),
              _buildPhoneField(_contact3Controller, 'Contact 3 (optional)', _contact3Focus, (phone) => _phone3 = phone.completeNumber),
              
              const Spacer(),
              
              const SizedBox(height: 24),
              
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: HimomTheme.outlineButton.copyWith(
                        minimumSize: const WidgetStatePropertyAll(Size(0, 56)),
                      ),
                      onPressed: _previousStep,
                      child: Text('Back', style: HimomTheme.buttonText.copyWith(color: HimomTheme.primaryBlue)),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      style: HimomTheme.secondaryButton.copyWith(
                        minimumSize: const WidgetStatePropertyAll(Size(0, 56)),
                      ),
                      onPressed: _completeSetup,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.check, size: 24),
                          const SizedBox(width: 8),
                          Text("Let's Go!", style: HimomTheme.buttonText),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPhoneField(TextEditingController controller, String label, FocusNode focusNode, Function(dynamic) onChanged) {
    return IntlPhoneField(
      controller: controller,
      focusNode: focusNode,
      autovalidateMode: _blurredNodes.contains(focusNode) 
          ? AutovalidateMode.onUserInteraction 
          : AutovalidateMode.disabled,
      decoration: InputDecoration(
        labelText: label,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: HimomTheme.primaryBlueLight, width: 2),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: HimomTheme.primaryBlue, width: 2),
        ),
      ),
      initialCountryCode: 'US',
      onChanged: onChanged,
      style: HimomTheme.bodyLarge,
      cursorColor: HimomTheme.primaryBlue,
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
}

class _PulsingEnableButton extends StatefulWidget {
  final VoidCallback onPressed;
  
  const _PulsingEnableButton({required this.onPressed});

  @override
  State<_PulsingEnableButton> createState() => _PulsingEnableButtonState();
}

class _PulsingEnableButtonState extends State<_PulsingEnableButton> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat(reverse: true);
    
    _scaleAnimation = Tween<double>(begin: 1.0, end: 1.1).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: _scaleAnimation,
      child: ElevatedButton(
        onPressed: widget.onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: HimomTheme.statusCritical, // Red background
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          minimumSize: Size.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          elevation: 4,
          shadowColor: HimomTheme.statusCritical.withOpacity(0.4),
        ),
        child: const Text(
          'Enable',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 13,
          ),
        ),
      ),
    );
  }
}
