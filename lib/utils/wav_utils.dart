import 'dart:typed_data';

/// Utilities for handling WAV audio format
class WavUtils {
  /// Wraps raw PCM data in a WAV header
  static Uint8List encodeWav(List<int> pcmData, {
    int sampleRate = 16000,
    int channels = 1,
    int bitsPerSample = 16,
  }) {
    final byteCount = pcmData.length * 2; // 16-bit = 2 bytes per sample
    final totalDataLen = byteCount + 36;
    
    final buffer = BytesBuilder();
    
    // RIFF header
    buffer.add("RIFF".codeUnits);
    buffer.add(_int32(totalDataLen));
    buffer.add("WAVE".codeUnits);
    
    // fmt chunk
    buffer.add("fmt ".codeUnits);
    buffer.add(_int32(16)); // Subchunk1Size (16 for PCM)
    buffer.add(_int16(1)); // AudioFormat (1 for PCM)
    buffer.add(_int16(channels));
    buffer.add(_int32(sampleRate));
    buffer.add(_int32(sampleRate * channels * (bitsPerSample ~/ 8))); // ByteRate
    buffer.add(_int16(channels * (bitsPerSample ~/ 8))); // BlockAlign
    buffer.add(_int16(bitsPerSample));
    
    // data chunk
    buffer.add("data".codeUnits);
    buffer.add(_int32(byteCount));
    
    // Write PCM data
    // Input is List<int> (samples), we need to write them as little-endian 16-bit integers
    final pcmBytes = ByteData(byteCount);
    for (int i = 0; i < pcmData.length; i++) {
      pcmBytes.setInt16(i * 2, pcmData[i], Endian.little);
    }
    buffer.add(pcmBytes.buffer.asUint8List());
    
    return buffer.toBytes();
  }
  
  static List<int> _int32(int value) {
    final b = ByteData(4);
    b.setInt32(0, value, Endian.little);
    return b.buffer.asUint8List();
  }
  
  static List<int> _int16(int value) {
    final b = ByteData(2);
    b.setInt16(0, value, Endian.little);
    return b.buffer.asUint8List();
  }
}
