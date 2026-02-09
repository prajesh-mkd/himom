/// Alert Model - Represents a distress detection event
/// 
/// This is the core data structure for tracking detected events,
/// their verification status, and Gemini analysis results.
class Alert {
  final String id;
  final String uid;                         // Elderly User ID
  final String type;                        // "AUDIO", "FALL", "INACTIVITY"
  final String status;                      // "OPEN", "RESOLVED", "FALSE_ALARM"
  final Map<String, dynamic> geminiAnalysis; // Gemini verification results
  final DateTime timestamp;
  final String? audioPath;                  // Path to audio clip if available
  final double? confidence;                 // Edge AI confidence score
  final String? edgeClass;                  // Detected class (Scream, Thud, etc.)

  Alert({
    required this.id,
    required this.uid,
    required this.type,
    required this.status,
    required this.geminiAnalysis,
    required this.timestamp,
    this.audioPath,
    this.confidence,
    this.edgeClass,
  });

  /// Create Alert from Firestore document
  factory Alert.fromMap(Map<String, dynamic> map, String documentId) {
    return Alert(
      id: documentId,
      uid: map['uid'] ?? '',
      type: map['type'] ?? 'AUDIO',
      status: map['status'] ?? 'OPEN',
      geminiAnalysis: Map<String, dynamic>.from(map['geminiAnalysis'] ?? {}),
      timestamp: map['timestamp'] != null 
          ? DateTime.fromMillisecondsSinceEpoch(map['timestamp'])
          : DateTime.now(),
      audioPath: map['audioPath'],
      confidence: map['confidence']?.toDouble(),
      edgeClass: map['edgeClass'],
    );
  }

  /// Convert Alert to Firestore document
  Map<String, dynamic> toMap() {
    return {
      'uid': uid,
      'type': type,
      'status': status,
      'geminiAnalysis': geminiAnalysis,
      'timestamp': timestamp.millisecondsSinceEpoch,
      'audioPath': audioPath,
      'confidence': confidence,
      'edgeClass': edgeClass,
    };
  }

  /// Create a copy with updated fields
  Alert copyWith({
    String? id,
    String? uid,
    String? type,
    String? status,
    Map<String, dynamic>? geminiAnalysis,
    DateTime? timestamp,
    String? audioPath,
    double? confidence,
    String? edgeClass,
  }) {
    return Alert(
      id: id ?? this.id,
      uid: uid ?? this.uid,
      type: type ?? this.type,
      status: status ?? this.status,
      geminiAnalysis: geminiAnalysis ?? this.geminiAnalysis,
      timestamp: timestamp ?? this.timestamp,
      audioPath: audioPath ?? this.audioPath,
      confidence: confidence ?? this.confidence,
      edgeClass: edgeClass ?? this.edgeClass,
    );
  }

  @override
  String toString() {
    return 'Alert(id: $id, type: $type, status: $status, confidence: $confidence, edgeClass: $edgeClass)';
  }
}

/// Alert Types
class AlertType {
  static const String audio = 'AUDIO';
  static const String fall = 'FALL';
  static const String inactivity = 'INACTIVITY';
}

/// Alert Status
class AlertStatus {
  static const String open = 'OPEN';
  static const String resolved = 'RESOLVED';
  static const String falseAlarm = 'FALSE_ALARM';
}
