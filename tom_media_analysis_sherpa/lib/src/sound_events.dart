/// Sound events with CED mini.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:tom_media_analysis/tom_media_analysis.dart';
import 'package:tom_media_sherpa/tom_media_sherpa.dart';

import 'base.dart';
import 'catalogue.dart';

/// Sound events ([MediaSoundEventAnalyzer]): CED mini over the 527 classes
/// of AudioSet ("Speech", "Music", "Dog", "Siren", …), streamed in windows
/// of ten seconds (CED's longest input); each class keeps the highest
/// probability any window gave it, so a dog barking for two seconds of an
/// hour is found. A last window shorter than a second is left out unless it
/// is the whole sound.
///
/// Not in the browser: sherpa-onnx's WebAssembly build has no audio
/// tagging, so [capabilities] says so there and [tag] throws
/// [MediaUnavailable] with that reason.
final class SherpaSoundEventAnalyzer extends SherpaAnalyzerBase<SherpaTagger>
    implements MediaSoundEventAnalyzer {
  /// An analyzer over [model] ([SherpaAnalysisModels.cedMini], fetched
  /// with the model store). Nothing is loaded until [capabilities] or
  /// [tag]; [open] loads at once.
  SherpaSoundEventAnalyzer(this.model, {super.engine});

  /// An analyzer with its model loaded; throws [MediaUnavailable] where
  /// the engine cannot run or has no tagging, [MediaFailed] where the model
  /// does not load.
  static Future<SherpaSoundEventAnalyzer> open(
    LocalModel model, {
    SherpaEngine? engine,
  }) async {
    final SherpaSoundEventAnalyzer analyzer = SherpaSoundEventAnalyzer(
      model,
      engine: engine,
    );
    await analyzer.load();
    return analyzer;
  }

  final LocalModel model;

  /// The window CED is given: ten seconds of 16 kHz sound.
  static const int window = 10 * 16000;

  /// The classes asked of each window: more than [tag]'s `top`, so that a
  /// class ranked lower in every window still competes for the result.
  static const int _perWindow = 20;

  @override
  String get what => 'sound event analyzer';

  @override
  Future<SherpaTagger> openOn(SherpaEngine engine) => engine.openTagger(
    model: model.path('model.int8.onnx'),
    labels: model.path('class_labels_indices.csv'),
  );

  @override
  Future<void> closeOn(SherpaTagger opened) => opened.close();

  @override
  Future<List<SoundEvent>> tag(
    Stream<AudioChunk> sound, {
    int top = 5,
    MediaProgressCallback? onProgress,
    TomCancellationToken cancel = TomCancellationToken.none,
  }) {
    if (top < 1) throw ArgumentError.value(top, 'top', 'at least one');
    return serially((SherpaTagger tagger) async {
      final Map<String, double> best = {};
      final Float32List buffer = Float32List(window);
      int filled = 0;
      int windows = 0;
      Duration read = Duration.zero;
      Future<void> run(int length) async {
        final List<SherpaEvent> events = await tagger.tag(
          Float32List.fromList(Float32List.sublistView(buffer, 0, length)),
          top: math.max(top, _perWindow),
        );
        for (final SherpaEvent e in events) {
          best[e.name] = math.max(best[e.name] ?? 0, e.probability);
        }
        windows++;
      }

      await for (final AudioChunk chunk in sound) {
        throwIfCancelled(cancel, 'sound events');
        final Float32List samples = sherpaSamplesOf(chunk, what);
        int at = 0;
        while (at < samples.length) {
          final int take = math.min(window - filled, samples.length - at);
          buffer.setRange(filled, filled + take, samples, at);
          filled += take;
          at += take;
          if (filled == window) {
            await run(window);
            filled = 0;
            throwIfCancelled(cancel, 'sound events');
          }
        }
        read = chunk.end;
        onProgress?.call(MediaProgress(done: read, note: '$windows windows'));
      }
      if (filled >= 16000 || (windows == 0 && filled > 0)) {
        await run(filled);
      }
      onProgress?.call(
        MediaProgress(done: read, total: read, note: '$windows windows'),
      );
      final List<MapEntry<String, double>> ranked = best.entries.toList()
        ..sort(
          (MapEntry<String, double> a, MapEntry<String, double> b) =>
              b.value.compareTo(a.value),
        );
      return [
        for (final MapEntry<String, double> e in ranked.take(top))
          SoundEvent(name: e.key, probability: e.value),
      ];
    });
  }
}
