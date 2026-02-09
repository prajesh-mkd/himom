# YAMNet Model Placeholder

This file should be replaced with the actual YAMNet TensorFlow Lite model.

## Download Instructions

1. Download from TensorFlow Hub:
   https://tfhub.dev/google/lite-model/yamnet/tflite/1

2. Or use the direct download link:
   https://storage.googleapis.com/tfhub-lite-models/google/lite-model/yamnet/tflite/1.tflite

3. Rename the downloaded file to `yamnet.tflite`

4. Place it in this directory: `assets/models/yamnet.tflite`

## Model Specifications

- Input: Audio waveform (16kHz, mono, 0.975 seconds = 15600 samples)
- Output: 521 audio event classes with confidence scores
- Size: ~3 MB
- Format: TensorFlow Lite (.tflite)

## Alternative: Using Flutter Asset Bundle

If you want to bundle the model with the app, add this to pubspec.yaml:

```yaml
flutter:
  assets:
    - assets/models/yamnet.tflite
    - assets/yamnet_class_map.csv
```
