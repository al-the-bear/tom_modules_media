/// Speech stretches with Silero VAD.
library;

import 'package:tom_media_analysis/tom_media_analysis.dart';
import 'package:tom_media_sherpa/tom_media_sherpa.dart';

import 'base.dart';

/// Where speech is ([MediaSpeechDetector]): Silero VAD streamed over the
/// sound, chunk by chunk, so an hour needs no more memory than a minute.
///
/// The settings are the ones the design measured (F1 0.92-0.98 on the
/// fixtures): a stretch ends after 0.3 s of silence, is at least 0.1 s
/// long and at most 30 s (a longer one is cut). A stretch is as Silero
/// marks it, with no margins and no level evening: for cutting sound into
/// pieces to transcribe, `openSpeechStretcher` of `tom_media_sherpa` adds
/// both.
final class SherpaSpeechDetector extends SherpaAnalyzerBase<SherpaEngine>
    implements MediaSpeechDetector {
  /// A detector over [vad] (Silero VAD, `sileroVad`, fetched with the model
  /// store). Nothing is loaded until [capabilities] or [detect]; [open]
  /// loads at once.
  SherpaSpeechDetector(
    this.vad, {
    super.engine,
    this.settings = defaultSettings,
  });

  /// A detector with its model loaded; throws [MediaUnavailable] where the
  /// engine cannot run, [MediaFailed] where the model does not load.
  static Future<SherpaSpeechDetector> open(
    LocalModel vad, {
    SherpaEngine? engine,
    SherpaDetectorSettings settings = defaultSettings,
  }) async {
    final SherpaSpeechDetector detector = SherpaSpeechDetector(
      vad,
      engine: engine,
      settings: settings,
    );
    await detector.load();
    return detector;
  }

  /// The settings the design measured.
  static const SherpaDetectorSettings defaultSettings = SherpaDetectorSettings(
    minSilence: Duration(milliseconds: 300),
    minSpeech: Duration(milliseconds: 100),
    maxSpeech: Duration(seconds: 30),
  );

  final LocalModel vad;
  final SherpaDetectorSettings settings;

  String get _modelPath => vad.path('silero_vad.onnx');

  @override
  String get what => 'speech detector';

  @override
  Future<SherpaEngine> openOn(SherpaEngine engine) async {
    // Opened once to see the model load; every run opens its own, the
    // detector holding the stream's state.
    await (await engine.openDetector(_modelPath, settings: settings)).close();
    return engine;
  }

  @override
  Future<void> closeOn(SherpaEngine opened) async {}

  @override
  Future<List<TimeSpan>> detect(
    Stream<AudioChunk> sound, {
    MediaProgressCallback? onProgress,
    TomCancellationToken cancel = TomCancellationToken.none,
  }) => serially((SherpaEngine engine) async {
    final SherpaDetector detector = await engine.openDetector(
      _modelPath,
      settings: settings,
    );
    final List<SherpaSpeech> found = [];
    Duration read = Duration.zero;
    try {
      await for (final AudioChunk chunk in sound) {
        throwIfCancelled(cancel, 'speech detection');
        found.addAll(await detector.accept(sherpaSamplesOf(chunk, what)));
        read = chunk.end;
        onProgress?.call(
          MediaProgress(done: read, note: '${found.length} stretches'),
        );
      }
      throwIfCancelled(cancel, 'speech detection');
      found.addAll(await detector.flush());
    } finally {
      await detector.close();
    }
    onProgress?.call(
      MediaProgress(done: read, total: read, note: '${found.length} stretches'),
    );
    return [
      for (final SherpaSpeech s in found)
        TimeSpan(
          sherpaFormat.durationOf(s.start),
          sherpaFormat.durationOf(s.start + s.length),
        ),
    ]..sort((TimeSpan a, TimeSpan b) => a.start.compareTo(b.start));
  });
}
