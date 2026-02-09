import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:google_generative_ai/google_generative_ai.dart';

/// GeminiVerifier - Cloud AI verification using Gemini 3.0 Flash
/// 
/// Purpose: Filter false alarms (TV sounds, media) using multimodal AI
/// 
/// Only called AFTER edge AI detects potential distress to:
/// - Minimize cloud costs
/// - Preserve battery
/// - Maintain privacy (only sends clips when needed)
class GeminiVerifier {
  static const String _modelName = 'gemini-3-flash-preview';
  
  // Verification prompt for Gemini
  static const String _systemPrompt = '''
You are Himom, a safety agent protecting elderly users. 
Your task is to analyze audio for signs of distress.

ANALYZE for:
1. Real human distress: screaming, crying for help, pain sounds, "help me", panic
2. Physical impact: fall sounds, thuds followed by silence, breaking glass
3. False alarms: TV/movie audio, music, laugh tracks, video games, phone ringtones

OUTPUT FORMAT (JSON only, no markdown):
{
  "status": "CRITICAL" or "FALSE_ALARM",
  "confidence": 0.0 to 1.0,
  "reasoning": "Brief explanation",
  "detected_sounds": ["list", "of", "sounds"],
  "is_media": true/false,
  "urgency": "HIGH", "MEDIUM", or "LOW"
}

CRITICAL status: Real human distress requiring immediate guardian notification
FALSE_ALARM status: Media sounds, background noise, or non-emergency audio
''';

  GenerativeModel? _model;
  GenerativeModel? _checkInModel; // Separate model for natural language generation
  final String apiKey;
  bool _isInitialized = false;
  
  /// Whether the verifier has been initialized
  bool get isInitialized => _isInitialized;

  GeminiVerifier({required this.apiKey});

  /// Initialize the Gemini model
  Future<void> initialize() async {
    if (_isInitialized) return;
    
    if (apiKey.isEmpty || apiKey == 'YOUR_GEMINI_API_KEY') {
      throw StateError('Gemini API key not configured');
    }
    
    // Main classifier model (Strict JSON)
    _model = GenerativeModel(
      model: _modelName,
      apiKey: apiKey,
      generationConfig: GenerationConfig(
        temperature: 0.1, // Low temperature for consistent classification
        topK: 1,
        topP: 0.95,
        maxOutputTokens: 1024,
      ),
      systemInstruction: Content.text(_systemPrompt),
    );

    // Check-in generator model (Natural Language)
    _checkInModel = GenerativeModel(
      model: _modelName,
      apiKey: apiKey,
      generationConfig: GenerationConfig(
        temperature: 0.7, // Higher temp for varied, natural questions
        topK: 1,
        topP: 0.95,
        maxOutputTokens: 64,
      ),
      systemInstruction: Content.text('You are a caring safety assistant via voice. Speak naturally.'),
    );
    
    _isInitialized = true;
    print('[GeminiVerifier] Initialized with model: $_modelName');
  }


  /// Verify audio clip for distress
  /// 
  /// Input: Audio file (WAV, MP3, etc.) or raw audio bytes
  /// Returns: VerificationResult with status and analysis
  Future<VerificationResult> verifyDistress(File audioFile) async {
    if (!_isInitialized || _model == null) {
      throw StateError('GeminiVerifier not initialized. Call initialize() first.');
    }
    
    try {
      // Read audio file
      final audioBytes = await audioFile.readAsBytes();
      final mimeType = _getMimeType(audioFile.path);
      
      // Create multimodal content
      final content = Content.multi([
        TextPart('Analyze this audio clip for signs of distress. Is this a real emergency or a false alarm (TV/media)?'),
        DataPart(mimeType, audioBytes),
      ]);
      
      // Generate response
      final response = await _model!.generateContent([content]);
      final responseText = response.text ?? '';
      
      // Parse JSON response
      return _parseResponse(responseText);
    } catch (e) {
      print('[GeminiVerifier] Verification error: $e');
      
      // On error, default to CRITICAL for safety
      return VerificationResult(
        status: VerificationStatus.critical,
        confidence: 0.5,
        reasoning: 'Verification failed: $e. Defaulting to CRITICAL for safety.',
        detectedSounds: [],
        isMedia: false,
        urgency: Urgency.high,
        rawResponse: e.toString(),
      );
    }
  }

  /// Verify audio from raw bytes
  Future<VerificationResult> verifyDistressFromBytes(
    Uint8List audioBytes, {
    String mimeType = 'audio/wav',
  }) async {
    if (!_isInitialized || _model == null) {
      throw StateError('GeminiVerifier not initialized. Call initialize() first.');
    }
    
    try {
      final content = Content.multi([
        TextPart('Analyze this audio clip for signs of distress. Is this a real emergency or a false alarm (TV/media)?'),
        DataPart(mimeType, audioBytes),
      ]);
      
      final response = await _model!.generateContent([content]);
      final responseText = response.text ?? '';
      
      return _parseResponse(responseText);
    } catch (e) {
      print('[GeminiVerifier] Verification error: $e');
      
      return VerificationResult(
        status: VerificationStatus.critical,
        confidence: 0.5,
        reasoning: 'Verification failed: $e. Defaulting to CRITICAL for safety.',
        detectedSounds: [],
        isMedia: false,
        urgency: Urgency.high,
        rawResponse: e.toString(),
      );
    }
  }

  /// Generate a context-aware question based on the detected sound
  Future<String> generateCheckIn(String soundClass) async {
    if (!_isInitialized || _checkInModel == null) {
      return "I heard a noise. Are you okay?";
    }
    
    // Clean up class name for better prompting
    String cleanClass = soundClass;
    if (soundClass == 'Simulated Distress') cleanClass = 'Test Alarm';
    
    try {
      final prompt = '''
You just detected a "$cleanClass" sound.
Generate a SHORT, caring, 1-sentence QUESTION to check on the elderly user.
Examples: 
- Thud -> Did you fall?
- Scream -> Do you need help?
- Cough -> Are you okay?
- Test Alarm -> This is a test. Can you hear me?

Output ONLY the question text. Keep it under 10 words. Must end with a question mark.
''';

      // Use specific check-in model to avoid system prompt JSON enforcement
      final response = await _checkInModel!.generateContent([Content.text(prompt)]);
      return response.text?.trim().replaceAll('"', '') ?? "I heard a noise. Are you okay?";
    } catch (e) {
      print('[GeminiVerifier] Check-in generation error: $e');
      return "I heard a noise. Are you okay?";
    }
  }

  /// Analyze user response to check-in
  Future<VerificationResult> verifyResponse(Uint8List audioBytes) async {
    if (!_isInitialized || _model == null) {
      // Default to CRITICAL if AI is down - safety first
      return VerificationResult(
        status: VerificationStatus.critical,
        confidence: 0.0,
        reasoning: 'AI not available',
        detectedSounds: [],
        isMedia: false,
        urgency: Urgency.high,
        rawResponse: 'AI not initialized',
        transcript: null,
      );
    }

    try {
      const prompt = '''
You are Himom. A potential distress sound was detected. You asked "Are you okay?".
The user responded with the attached audio.

ANALYZE THE RESPONSE:
1. SAFE: User explicitly says they are fine (e.g., "I'm okay", "Just dropped a pan", "I'm fine").
2. DISTRESS: User asks for help, groans, screams, or is SILENT (background noise only).
3. UNKNOWN/AMBIGUOUS: Treat as DISTRESS.

OUTPUT JSON ONLY:
{
  "status": "SAFE" or "DISTRESS",
  "confidence": 0.0 to 1.0,
  "reasoning": "Brief explanation",
  "transcript": "Transcribe exactly what the user said (or [Silence], [Groan])"
}
''';

      final content = Content.multi([
        TextPart(prompt),
        DataPart('audio/wav', audioBytes),
      ]);

      final response = await _model!.generateContent([content]);
      final responseText = response.text ?? '';
      
      // Parse ad-hoc JSON
      String jsonStr = responseText.trim();
      if (jsonStr.startsWith('```json')) jsonStr = jsonStr.substring(7);
      if (jsonStr.startsWith('```')) jsonStr = jsonStr.substring(3);
      if (jsonStr.endsWith('```')) jsonStr = jsonStr.substring(0, jsonStr.length - 3);
      
      final json = jsonDecode(jsonStr) as Map<String, dynamic>;
      final statusStr = (json['status'] as String?)?.toUpperCase() ?? 'DISTRESS';
      
      String transcript = (json['transcript'] as String?) ?? (json['transcipt'] as String?) ?? '[Unintelligible]';
      if (transcript.isEmpty) transcript = '[Silence]';

      return VerificationResult(
        status: statusStr == 'SAFE' ? VerificationStatus.falseAlarm : VerificationStatus.critical,
        confidence: (json['confidence'] as num?)?.toDouble() ?? 0.5,
        reasoning: json['reasoning'] as String? ?? 'No reasoning',
        detectedSounds: [], // Not needed for response analysis
        isMedia: false,
        urgency: statusStr == 'SAFE' ? Urgency.low : Urgency.high,
        rawResponse: responseText,
        transcript: transcript,
      );

    } catch (e) {
      print('[GeminiVerifier] Response analysis error: $e');
      // Default to DISTRESS if analysis fails
      return VerificationResult(
        status: VerificationStatus.critical,
        confidence: 0.5,
        reasoning: 'Analysis failed: $e',
        detectedSounds: [],
        isMedia: false,
        urgency: Urgency.high,
        rawResponse: e.toString(),
        transcript: 'Analyzed failed: $e', // Show error in SMS
      );
    }
  }

  /// Parse Gemini response JSON for standard verification
  VerificationResult _parseResponse(String responseText) {
    try {
      // Clean response (remove markdown code blocks if present)
      String jsonStr = responseText.trim();
      if (jsonStr.startsWith('```json')) {
        jsonStr = jsonStr.substring(7);
      }
      if (jsonStr.startsWith('```')) {
        jsonStr = jsonStr.substring(3);
      }
      if (jsonStr.endsWith('```')) {
        jsonStr = jsonStr.substring(0, jsonStr.length - 3);
      }
      jsonStr = jsonStr.trim();
      
      final json = jsonDecode(jsonStr) as Map<String, dynamic>;
      
      final statusStr = (json['status'] as String?)?.toUpperCase() ?? 'CRITICAL';
      final status = statusStr == 'FALSE_ALARM' 
          ? VerificationStatus.falseAlarm 
          : VerificationStatus.critical;
      
      final urgencyStr = (json['urgency'] as String?)?.toUpperCase() ?? 'HIGH';
      final urgency = switch (urgencyStr) {
        'LOW' => Urgency.low,
        'MEDIUM' => Urgency.medium,
        _ => Urgency.high,
      };
      
      return VerificationResult(
        status: status,
        confidence: (json['confidence'] as num?)?.toDouble() ?? 0.5,
        reasoning: json['reasoning'] as String? ?? 'No reasoning provided',
        detectedSounds: (json['detected_sounds'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ?? [],
        isMedia: json['is_media'] as bool? ?? false,
        urgency: urgency,
        rawResponse: responseText,
        transcript: null,
      );
    } catch (e) {
      print('[GeminiVerifier] Parse error: $e');
      print('[GeminiVerifier] Raw response: $responseText');
      
      // Default to CRITICAL if parsing fails
      return VerificationResult(
        status: VerificationStatus.critical,
        confidence: 0.5,
        reasoning: 'Failed to parse response. Defaulting to CRITICAL.',
        detectedSounds: [],
        isMedia: false,
        urgency: Urgency.high,
        rawResponse: responseText,
        transcript: null,
      );
    }
  }

  /// Get MIME type from file extension
  String _getMimeType(String path) {
    final ext = path.split('.').last.toLowerCase();
    return switch (ext) {
      'wav' => 'audio/wav',
      'mp3' => 'audio/mp3',
      'aac' => 'audio/aac',
      'm4a' => 'audio/m4a',
      'ogg' => 'audio/ogg',
      'flac' => 'audio/flac',
      _ => 'audio/wav',
    };
  }

  /// Clean up resources
  void dispose() {
    _model = null;
    _isInitialized = false;
  }
}

/// Verification status
enum VerificationStatus {
  critical,   // Real distress - notify guardian immediately
  falseAlarm, // Media/background noise - no action needed
}

/// Urgency level
enum Urgency {
  high,
  medium,
  low,
}

/// Result of Gemini verification
class VerificationResult {
  final VerificationStatus status;
  final double confidence;
  final String reasoning;
  final List<String> detectedSounds;
  final bool isMedia;
  final Urgency urgency;
  final String rawResponse;
  final String? transcript;

  VerificationResult({
    required this.status,
    required this.confidence,
    required this.reasoning,
    required this.detectedSounds,
    required this.isMedia,
    required this.urgency,
    required this.rawResponse,
    this.transcript,
  });

  /// Whether this requires immediate guardian notification
  bool get requiresNotification => status == VerificationStatus.critical;

  /// Convert to map for Firestore storage
  Map<String, dynamic> toMap() {
    return {
      'status': status == VerificationStatus.critical ? 'CRITICAL' : 'FALSE_ALARM',
      'confidence': confidence,
      'reasoning': reasoning,
      'detected_sounds': detectedSounds,
      'is_media': isMedia,
      'urgency': switch (urgency) {
        Urgency.high => 'HIGH',
        Urgency.medium => 'MEDIUM',
        Urgency.low => 'LOW',
      },
      'transcript': transcript,
    };
  }

  @override
  String toString() {
    return 'VerificationResult(status: $status, transcript: $transcript)';
  }
}
