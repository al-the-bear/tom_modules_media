/// What the three sherpa-onnx analyzers share: the engine, loading once,
/// one call at a time, and the sound they take.
library;

import 'dart:typed_data';

import 'package:tom_media_analysis/tom_media_analysis.dart';
import 'package:tom_media_sherpa/tom_media_sherpa.dart';

/// An analyzer over one thing the engine opens ([T]): loaded on the first
/// call or by `open`, a load that failed tried again on the next call, the
/// calls served one after another, freed by [dispose].
abstract base class SherpaAnalyzerBase<T extends Object>
    implements MediaAnalyzer {
  SherpaAnalyzerBase({SherpaEngine? engine}) : _engine = engine;

  SherpaEngine? _engine;
  Future<T>? _loaded;
  Future<void> _turn = Future<void>.value();
  bool _disposed = false;

  /// What the analyzer does, for messages: "speech detection".
  String get what;

  /// The sound every call takes: 16 kHz mono (more channels are averaged).
  PcmFormat get inputFormat => sherpaFormat;

  /// Opens what the analyzer runs on [engine].
  Future<T> openOn(SherpaEngine engine);

  /// Frees what [openOn] opened.
  Future<void> closeOn(T opened);

  /// The engine the analyzer runs on, once loaded.
  SherpaEngine get engine => _engine!;

  /// Loads the analyzer's models: throws [MediaUnavailable] where the
  /// engine cannot run here, [MediaFailed] where a model does not load.
  Future<T> load() {
    final Future<T>? loading = _loaded;
    if (loading != null) return loading;
    final Future<T> started = () async {
      final SherpaEngine engine = _engine ??= await SherpaEngine.start();
      return openOn(engine);
    }();
    _loaded = started;
    started.ignore();
    return started.catchError((Object error) {
      _loaded = null;
      throw error;
    });
  }

  @override
  Future<MediaCapability> capabilities({
    TomCancellationToken cancel = TomCancellationToken.none,
  }) async {
    if (_disposed) {
      return MediaCapability.unavailable('The $what was disposed.');
    }
    try {
      await load();
      return const MediaCapability.available();
    } on MediaException catch (e) {
      return MediaCapability.unavailable(
        [e.message, ?e.detail].join(' '),
        code: e.code,
      );
    }
  }

  /// Runs [body] after every call before it has finished: the engine serves
  /// one request after another, and a model is one instance.
  Future<R> serially<R>(Future<R> Function(T opened) body) {
    final Future<R> run = _turn.then((_) async {
      if (_disposed) throw MediaFailed('The $what was disposed.');
      return body(await load());
    });
    _turn = run.then((_) {}, onError: (Object _) {});
    return run;
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await _turn;
    final Future<T>? loading = _loaded;
    if (loading == null) return;
    try {
      await closeOn(await loading);
    } on Object {
      // Never loaded: nothing to free.
    }
  }
}

/// The samples of [chunk] as the models take them: 16 kHz, its channels
/// averaged. Any other rate is refused, naming the extractor's or the
/// recorder's way to ask for 16 kHz; so is a sample that is not a finite
/// number, since sherpa-onnx aborts the whole process on one ("mel energy
/// is nan") instead of failing the call.
Float32List sherpaSamplesOf(AudioChunk chunk, String what) {
  final Float32List samples = chunk.samples;
  for (int i = 0; i < samples.length; i++) {
    if (!samples[i].isFinite) {
      throw MediaFailed(
        'The sound given to the $what holds a sample that is not a number.',
        detail:
            'sample ${i ~/ chunk.format.channels} of the chunk at '
            '${chunk.start} is ${samples[i]}',
      );
    }
  }
  final PcmFormat format = chunk.format;
  if (format.sampleRate != sherpaFormat.sampleRate) {
    throw MediaUnsupported(
      'The $what takes sound at 16 kHz.',
      detail:
          'got ${format.sampleRate} Hz; ask the extractor or the recorder '
          'for PcmFormat.speech',
    );
  }
  final int channels = format.channels;
  if (channels == 1) return chunk.samples;
  final Float32List mono = Float32List(chunk.samples.length ~/ channels);
  for (int i = 0; i < mono.length; i++) {
    double sum = 0;
    for (int c = 0; c < channels; c++) {
      sum += chunk.samples[i * channels + c];
    }
    mono[i] = sum / channels;
  }
  return mono;
}

/// Throws [TomOperationCancelled] for [operation] once [cancel] is set.
void throwIfCancelled(TomCancellationToken cancel, String operation) {
  if (cancel.isCancelled) {
    throw TomOperationCancelled(operation, cancel.reason);
  }
}
