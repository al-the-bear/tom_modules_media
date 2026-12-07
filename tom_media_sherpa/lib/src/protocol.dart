/// The requests a backend serves, the same for the isolate and the Web
/// Worker: `{id, op, args}` in, `{id, ok, result | error}` out.
library;

import 'engine.dart';

abstract final class SherpaOp {
  /// `{handle, model, threads}`: loads a recognizer.
  static const String openRecognizer = 'openRecognizer';

  /// `{handle, samples}` → `{text, tokens, times, language}`.
  static const String recognize = 'recognize';

  /// `{handle, model, threads}`: Whisper told another language.
  static const String setLanguage = 'setLanguage';

  /// `{handle, model, threshold, minSilence, minSpeech, maxSpeech}`: opens
  /// a voice activity detector.
  static const String openDetector = 'openDetector';

  /// `{handle, samples}` → `[start, length, start, length, …]`.
  static const String accept = 'accept';

  /// `{handle}` → the same as [accept].
  static const String flush = 'flush';

  /// `{handle, segmentation, embedding, threads, speakers, threshold,
  /// minSpeech, minSilence}`: opens speaker separation.
  static const String openDiarizer = 'openDiarizer';

  /// `{handle, samples}` → `[start, end, speaker, start, end, speaker, …]`.
  static const String diarize = 'diarize';

  /// `{handle, model, labels, threads}`: opens sound-event tagging (CED).
  /// Not served by the Web Worker: sherpa-onnx's WebAssembly build has no
  /// audio tagging.
  static const String openTagger = 'openTagger';

  /// `{handle, samples, top}` → `[name, probability, name, probability, …]`,
  /// the most likely first.
  static const String tag = 'tag';

  /// `{handle}`: frees a recognizer, a detector, a diarizer or a tagger.
  static const String close = 'close';
}

/// Silero VAD takes 512 samples at a time.
const int sherpaVadWindow = 512;

SherpaRecognition recognitionFromMessage(Object? message) {
  final Map<Object?, Object?> m = message! as Map<Object?, Object?>;
  return SherpaRecognition(
    text: (m['text'] as String? ?? '').trim(),
    tokens: [for (final Object? t in m['tokens'] as List? ?? const []) '$t'],
    times: [
      for (final Object? t in m['times'] as List? ?? const [])
        (t! as num).toDouble(),
    ],
    language: m['language'] as String? ?? '',
  );
}

List<SherpaSpeech> speechFromMessage(Object? message) {
  final List<Object?> flat = message! as List<Object?>;
  return [
    for (int i = 0; i + 1 < flat.length; i += 2)
      (start: (flat[i]! as num).toInt(), length: (flat[i + 1]! as num).toInt()),
  ];
}

List<SherpaTurn> turnsFromMessage(Object? message) {
  final List<Object?> flat = message! as List<Object?>;
  return [
    for (int i = 0; i + 2 < flat.length; i += 3)
      (
        start: (flat[i]! as num).toDouble(),
        end: (flat[i + 1]! as num).toDouble(),
        speaker: (flat[i + 2]! as num).toInt(),
      ),
  ];
}

List<SherpaEvent> eventsFromMessage(Object? message) {
  final List<Object?> flat = message! as List<Object?>;
  return [
    for (int i = 0; i + 1 < flat.length; i += 2)
      (name: flat[i]! as String, probability: (flat[i + 1]! as num).toDouble()),
  ];
}

/// Whisper writes its language as `<|de|>`; the code alone.
String sherpaLanguageCode(String raw) => raw.replaceAll(RegExp(r'[<|>]'), '');
