import 'dart:isolate';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'theme/himom_theme.dart';
import 'services/himom_service.dart';
import 'screens/home_screen.dart';
import 'screens/setup_screen.dart';

/// Himom - Ambient Guardian for Elderly Safety
/// 
/// A "Set and Forget" Android app that transforms an elderly user's phone
/// into a 24/7 safety monitor using:
/// - Edge AI (YAMNet TFLite) for local distress detection
/// - Cloud AI (Gemini 3.0 Flash) for false alarm filtering
/// - SMS alerts sent directly to emergency contacts
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Register port for Background -> UI communication (SMS Bridge)
  final receivePort = ReceivePort();
  IsolateNameServer.removePortNameMapping('himom_ui_port');
  IsolateNameServer.registerPortWithName(receivePort.sendPort, 'himom_ui_port');
  
  receivePort.listen((message) {
    if (message is Map && message['action'] == 'send_sms') {
      final phone = message['phone'] as String?;
      final text = message['message'] as String?;
      if (phone != null && text != null) {
        _sendSmsBridge(phone, text);
      }
    }
  });
  
  // Load environment variables (API keys etc.)
  try {
    await dotenv.load(fileName: '.env');
    debugPrint('[Himom] Environment loaded');
  } catch (e) {
    debugPrint('[Himom] Environment load error: $e');
  }
  
  // Lock orientation to portrait for elderly accessibility
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  
  // Set system UI style
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      systemNavigationBarColor: HimomTheme.backgroundLight,
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
  );
  
  // Initialize background service
  try {
    await HimomService.initializeService();
    debugPrint('[Himom] Background service initialized');
  } catch (e) {
    debugPrint('[Himom] Background service initialization error: $e');
  }
  
  // Check if setup is complete
  final prefs = await SharedPreferences.getInstance();
  final setupComplete = prefs.getBool('setup_complete') ?? false;
  
  runApp(HimomApp(setupComplete: setupComplete));
}

/// Send SMS via native channel (Bridge execution)
Future<void> _sendSmsBridge(String phone, String message) async {
  const platform = MethodChannel('com.himom.himom/service');
  try {
    debugPrint('[Main] Bridging SMS to native via Isolate Port: $phone');
    await platform.invokeMethod('sendSms', {'phone': phone, 'message': message});
  } catch (e) {
    debugPrint('[Main] SmsBridge Error: $e');
  }
}

class HimomApp extends StatelessWidget {
  final bool setupComplete;
  
  const HimomApp({super.key, required this.setupComplete});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Himom',
      debugShowCheckedModeBanner: false,
      theme: HimomTheme.lightTheme,
      home: HimomSplashScreen(setupComplete: setupComplete),
    );
  }
}

/// Splash screen with brief loading animation
class HimomSplashScreen extends StatefulWidget {
  final bool setupComplete;
  
  const HimomSplashScreen({super.key, required this.setupComplete});

  @override
  State<HimomSplashScreen> createState() => _HimomSplashScreenState();
}

class _HimomSplashScreenState extends State<HimomSplashScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;
  late Animation<double> _opacityAnimation;

  @override
  void initState() {
    super.initState();
    
    _controller = AnimationController(
      duration: const Duration(milliseconds: 1500),
      vsync: this,
    );
    
    _scaleAnimation = Tween<double>(begin: 0.5, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.elasticOut),
    );
    
    _opacityAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeIn),
    );
    
    _controller.forward();
    
    // Navigate after splash
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) {
        final destination = widget.setupComplete
            ? const HomeScreen()
            : const SetupScreen();
        
        Navigator.of(context).pushReplacement(
          PageRouteBuilder(
            pageBuilder: (context, animation, secondaryAnimation) =>
                destination,
            transitionsBuilder:
                (context, animation, secondaryAnimation, child) {
              return FadeTransition(opacity: animation, child: child);
            },
            transitionDuration: const Duration(milliseconds: 500),
          ),
        );
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: HimomTheme.primaryBlue,
      body: Center(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, child) {
            return Opacity(
              opacity: _opacityAnimation.value,
              child: Transform.scale(
                scale: _scaleAnimation.value,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Logo/Icon
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.2),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.shield,
                        size: 80,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 24),
                    
                    // App Name
                    Text(
                      'Himom',
                      style: HimomTheme.headingLarge.copyWith(
                        color: Colors.white,
                        fontSize: 40,
                      ),
                    ),
                    const SizedBox(height: 8),
                    
                    // Tagline
                    Text(
                      'Your Ambient Guardian',
                      style: HimomTheme.bodyLarge.copyWith(
                        color: Colors.white.withOpacity(0.8),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
