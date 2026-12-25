# Changelog

## 0.2.1

- `lib/` formatted with the Dart 3.14 formatter (pub.dev's static-analysis points).

## 0.2.0

- Flutter 3.50 and Dart 3.14: the floors are `sdk: ^3.14.0` and `flutter: ">=3.50.0"`.

## 0.1.0

Audio analysis over sherpa-onnx: `SherpaSpeechDetector` (Silero VAD),
`SherpaSpeakerAnalyzer` (pyannote segmentation 3.0 with 3D-Speaker CAM++,
the number of speakers when known), `SherpaSoundEventAnalyzer` (CED mini in
ten-second windows; unavailable in the browser), and the catalogue of their
models, `SherpaAnalysisModels`.
