/// Who speaks when, with pyannote segmentation and 3D-Speaker CAM++.
library;

import 'dart:typed_data';

import 'package:tom_media_analysis/tom_media_analysis.dart';
import 'package:tom_media_sherpa/tom_media_sherpa.dart';

import 'base.dart';
import 'catalogue.dart';

/// Who speaks when ([MediaSpeakerAnalyzer]): sherpa-onnx's speaker
/// diarization, pyannote segmentation 3.0 finding speech and speaker
/// changes in ten-second windows and 3D-Speaker CAM++ telling the voices
/// apart, clustered over the whole sound.
///
/// The clustering needs the whole sound, so [separate] collects the
/// stream's samples (64 kB per second of 16 kHz sound, 230 MB an hour) and
/// separates once it has ended. Speakers are named `S1`, `S2`, … in the
/// order they first speak. Given the number of [separate]'s `speakers`,
/// the clustering forms exactly that many; without it a cluster threshold
/// (0.5) decides, which undercounts similar voices
/// (`media_measurements.md` §7: two or three found among five or six women
/// reading in turn).
///
/// In the browser the same models run in `tom_media_sherpa`'s Web Worker,
/// through sherpa-onnx's JavaScript wrapper.
final class SherpaSpeakerAnalyzer extends SherpaAnalyzerBase<SherpaEngine>
    implements MediaSpeakerAnalyzer {
  /// An analyzer over [segmentation] and [embedding]
  /// ([SherpaAnalysisModels.speakerSegmentation] and
  /// [SherpaAnalysisModels.speakerEmbedding], fetched with the model
  /// store). Nothing is loaded until [capabilities] or [separate]; [open]
  /// loads at once.
  SherpaSpeakerAnalyzer({
    required this.segmentation,
    required this.embedding,
    super.engine,
    this.threshold = 0.5,
  });

  /// An analyzer with its models loaded; throws [MediaUnavailable] where
  /// the engine cannot run, [MediaFailed] where a model does not load.
  static Future<SherpaSpeakerAnalyzer> open({
    required LocalModel segmentation,
    required LocalModel embedding,
    SherpaEngine? engine,
    double threshold = 0.5,
  }) async {
    final SherpaSpeakerAnalyzer analyzer = SherpaSpeakerAnalyzer(
      segmentation: segmentation,
      embedding: embedding,
      engine: engine,
      threshold: threshold,
    );
    await analyzer.load();
    return analyzer;
  }

  final LocalModel segmentation;
  final LocalModel embedding;

  /// The cluster threshold used when the number of speakers is not given:
  /// lower finds more speakers.
  final double threshold;

  /// The diarizer open now and the number of speakers it was opened for:
  /// sherpa-onnx takes the number when the diarizer is made.
  SherpaDiarizer? _diarizer;
  int? _openFor;

  @override
  String get what => 'speaker analyzer';

  Future<SherpaDiarizer> _diarizerFor(
    SherpaEngine engine,
    int? speakers,
  ) async {
    final SherpaDiarizer? open = _diarizer;
    if (open != null && _openFor == speakers) return open;
    _diarizer = null;
    await open?.close();
    final SherpaDiarizer made = await engine.openDiarizer(
      segmentation: segmentation.path('model.int8.onnx'),
      embedding: embedding.path(
        SherpaAnalysisModels.speakerEmbedding.downloads.single.name,
      ),
      settings: SherpaDiarizerSettings(
        speakers: speakers,
        threshold: threshold,
      ),
    );
    _openFor = speakers;
    return _diarizer = made;
  }

  @override
  Future<SherpaEngine> openOn(SherpaEngine engine) async {
    await _diarizerFor(engine, null);
    return engine;
  }

  @override
  Future<void> closeOn(SherpaEngine opened) async {
    await _diarizer?.close();
    _diarizer = null;
  }

  @override
  Future<List<SpeakerTurn>> separate(
    Stream<AudioChunk> sound, {
    int? speakers,
    MediaProgressCallback? onProgress,
    TomCancellationToken cancel = TomCancellationToken.none,
  }) {
    if (speakers != null && speakers < 1) {
      throw ArgumentError.value(speakers, 'speakers', 'at least one');
    }
    return serially((SherpaEngine engine) async {
      final List<Float32List> parts = [];
      int length = 0;
      Duration read = Duration.zero;
      await for (final AudioChunk chunk in sound) {
        throwIfCancelled(cancel, 'speaker separation');
        final Float32List part = sherpaSamplesOf(chunk, what);
        parts.add(part);
        length += part.length;
        read = chunk.end;
        onProgress?.call(MediaProgress(done: read, note: 'reading'));
      }
      throwIfCancelled(cancel, 'speaker separation');
      final Float32List samples = Float32List(length);
      int at = 0;
      for (final Float32List part in parts) {
        samples.setAll(at, part);
        at += part.length;
      }
      parts.clear();
      onProgress?.call(MediaProgress(done: read, note: 'separating'));
      final SherpaDiarizer diarizer = await _diarizerFor(engine, speakers);
      final List<SherpaTurn> turns = await diarizer.diarize(samples);
      throwIfCancelled(cancel, 'speaker separation');
      onProgress?.call(MediaProgress(done: read, total: read));
      return speakerTurnsOf(turns);
    });
  }
}

/// The engine's turns as the model holds them: sorted by start, the
/// speakers named `S1`, `S2`, … in the order they first speak.
List<SpeakerTurn> speakerTurnsOf(List<SherpaTurn> turns) {
  final List<SherpaTurn> sorted = [...turns]
    ..sort((SherpaTurn a, SherpaTurn b) => a.start.compareTo(b.start));
  final Map<int, String> names = {};
  Duration at(double seconds) =>
      Duration(microseconds: (seconds * 1e6).round());
  return [
    for (final SherpaTurn t in sorted)
      SpeakerTurn(
        span: TimeSpan(at(t.start), at(t.end)),
        speaker: names.putIfAbsent(t.speaker, () => 'S${names.length + 1}'),
      ),
  ];
}
