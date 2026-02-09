import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:tflite_flutter/tflite_flutter.dart';

/// EdgeClassifier - Local audio classification using YAMNet TensorFlow Lite
/// 
/// This runs entirely on-device for:
/// - Privacy: Audio never leaves the phone unless distress is detected
/// - Battery: No network calls for routine monitoring
/// - Speed: Instant classification (~20ms per inference)
/// 
/// Detects: Screams, Thuds, Crashes, Breaking sounds
class EdgeClassifier {
  static const String _modelPath = 'assets/models/yamnet.tflite';
  static const String _classMapPath = 'assets/yamnet_class_map.csv';
  
  // YAMNet expects 16kHz mono audio, 0.975 second window
  static const int sampleRate = 16000;
  static const int windowSamples = 15600; // 0.975s * 16000
  
  // Confidence threshold for triggering cloud verification
  static const double distressThreshold = 0.85;
  
  // Distress-related class indices in YAMNet (521 classes total)
  // These are approximate - actual indices from yamnet_class_map.csv
  static const List<String> distressClasses = [
    'Scream',
    'Screaming',
    'Shout',
    'Yell',
    'Crying, sobbing',
    'Whimper',
    // 'Groan', // Removed for privacy (ambiguous)
    'Thud',
    'Crash',
    'Breaking',
    'Smash, crash',
    'Glass shatter',
    'Thump, thud',
    'Bang',
    'Slap, smack',
    'Whack, thwack',
    'Explosion',
    'Gunshot, gunfire',
  ];
  
  Interpreter? _interpreter;
  List<String> _classLabels = [];
  Map<String, int> _classIndexMap = {};
  bool _isInitialized = false;
  
  /// Initialize the TFLite interpreter and load class labels
  Future<void> initialize() async {
    if (_isInitialized) return;
    
    try {
      // Load TFLite model
      _interpreter = await Interpreter.fromAsset(_modelPath);
      
      // Load class labels from CSV
      final classMapData = await rootBundle.loadString(_classMapPath);
      final lines = classMapData.split('\n');
      
      for (int i = 1; i < lines.length; i++) { // Skip header
        final parts = lines[i].split(',');
        if (parts.length >= 3) {
          final index = int.tryParse(parts[0]) ?? i - 1;
          final label = parts[2].replaceAll('"', '').trim();
          _classLabels.add(label);
          _classIndexMap[label] = index;
        }
      }
      
      _isInitialized = true;
      print('[EdgeClassifier] Initialized with ${_classLabels.length} classes');
    } catch (e) {
      print('[EdgeClassifier] Initialization error: $e');
      rethrow;
    }
  }
  
  /// Check if classifier is ready
  bool get isInitialized => _isInitialized;
  
  /// Classify audio buffer and detect distress
  /// 
  /// Input: Raw audio samples (Float32, 16kHz, mono)
  /// Returns: ClassificationResult with detected class and confidence
  Future<ClassificationResult> classify(Float32List audioBuffer) async {
    if (!_isInitialized || _interpreter == null) {
      throw StateError('EdgeClassifier not initialized. Call initialize() first.');
    }
    
    // Ensure correct buffer size
    Float32List processedBuffer;
    if (audioBuffer.length != windowSamples) {
      processedBuffer = _resizeBuffer(audioBuffer);
    } else {
      processedBuffer = audioBuffer;
    }
    
    // Prepare input tensor [1, 15600]
    final input = processedBuffer.reshape([1, windowSamples]);
    
    // Prepare output tensor [1, 521] for class scores
    final output = List.generate(1, (_) => List.filled(521, 0.0));
    
    // Run inference
    _interpreter!.run(input, output);
    
    // Find top prediction
    final scores = output[0];
    int topIndex = 0;
    double topScore = scores[0];
    
    for (int i = 1; i < scores.length; i++) {
      if (scores[i] > topScore) {
        topScore = scores[i];
        topIndex = i;
      }
    }
    
    final topClass = topIndex < _classLabels.length 
        ? _classLabels[topIndex] 
        : 'Unknown';
    
    // Check if this is a distress class
    final isDistress = _isDistressClass(topClass);
    final meetsThreshold = topScore >= distressThreshold;
    
    // Also check for any distress class in top-K predictions
    final distressInTopK = _findDistressInTopK(scores, 5);
    
    return ClassificationResult(
      topClass: topClass,
      confidence: topScore,
      isDistress: isDistress && meetsThreshold,
      distressInTopK: distressInTopK,
      allScores: Map.fromIterables(
        _classLabels.take(scores.length),
        scores.map((s) => s.toDouble()),
      ),
    );
  }
  
  /// Check if class name matches distress categories
  bool _isDistressClass(String className) {
    final lowerClass = className.toLowerCase();
    for (final distressClass in distressClasses) {
      if (lowerClass.contains(distressClass.toLowerCase()) ||
          distressClass.toLowerCase().contains(lowerClass)) {
        return true;
      }
    }
    return false;
  }
  
  /// Find highest-scoring distress class in top-K predictions
  DistressDetection? _findDistressInTopK(List<double> scores, int k) {
    // Get indices sorted by score (descending)
    final indexedScores = <MapEntry<int, double>>[];
    for (int i = 0; i < scores.length; i++) {
      indexedScores.add(MapEntry(i, scores[i]));
    }
    indexedScores.sort((a, b) => b.value.compareTo(a.value));
    
    // Check top-K for distress classes
    for (int i = 0; i < k && i < indexedScores.length; i++) {
      final entry = indexedScores[i];
      final className = entry.key < _classLabels.length 
          ? _classLabels[entry.key] 
          : 'Unknown';
      
      if (_isDistressClass(className) && entry.value >= distressThreshold) {
        return DistressDetection(
          className: className,
          confidence: entry.value,
          rank: i + 1,
        );
      }
    }
    
    return null;
  }
  
  /// Resize audio buffer to required window size
  Float32List _resizeBuffer(Float32List buffer) {
    if (buffer.length >= windowSamples) {
      // Take the last windowSamples
      return Float32List.fromList(
        buffer.sublist(buffer.length - windowSamples),
      );
    } else {
      // Pad with zeros
      final padded = Float32List(windowSamples);
      padded.setRange(0, buffer.length, buffer);
      return padded;
    }
  }
  
  /// Clean up resources
  void dispose() {
    _interpreter?.close();
    _interpreter = null;
    _isInitialized = false;
  }
}

/// Result of audio classification
class ClassificationResult {
  final String topClass;
  final double confidence;
  final bool isDistress;
  final DistressDetection? distressInTopK;
  final Map<String, double> allScores;

  ClassificationResult({
    required this.topClass,
    required this.confidence,
    required this.isDistress,
    this.distressInTopK,
    this.allScores = const {},
  });
  
  /// Whether to trigger cloud verification
  bool get shouldVerify => isDistress || distressInTopK != null;
  
  /// Get the relevant distress class and confidence
  String get distressClass => distressInTopK?.className ?? topClass;
  double get distressConfidence => distressInTopK?.confidence ?? confidence;

  @override
  String toString() {
    return 'ClassificationResult(topClass: $topClass, confidence: ${confidence.toStringAsFixed(3)}, isDistress: $isDistress)';
  }
}

/// Detected distress in top-K predictions
class DistressDetection {
  final String className;
  final double confidence;
  final int rank;

  DistressDetection({
    required this.className,
    required this.confidence,
    required this.rank,
  });

  @override
  String toString() {
    return 'DistressDetection(class: $className, confidence: ${confidence.toStringAsFixed(3)}, rank: $rank)';
  }
}
