/// An engine without sherpa-onnx, for tests of what is built on it.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'engine.dart';

/// Answers a recognizer's [samples] as a test wants it.
typedef FakeRecognition =
    SherpaRecognition Function(
      SherpaRecognizerModel model,
      Float32List samples,
    );

/// Answers a tagger's window (16 kHz mono) as a test wants it.
typedef FakeTagging = List<SherpaEvent> Function(Float32List samples);

/// An engine in the calling isolate: its detector calls a window of 512
/// samples speech when its peak is above [speechAbove] (stretches end after
/// [minSilence] windows of silence), its recognizer answers [recognize].
final class FakeSherpaEngine extends SherpaEngine {
  FakeSherpaEngine({
    FakeRecognition? recognize,
    this.speechAbove = 0.05,
    this.minSilence = 12,
    this.failOpen,
    this.tagsSoundEvents = true,
    FakeTagging? tag,
  }) : _tag = tag ?? _loudness,
       _recognize =
           recognize ??
           ((SherpaRecognizerModel m, Float32List s) =>
               SherpaRecognition(text: '${s.length} samples'));

  final FakeRecognition _recognize;
  final FakeTagging _tag;

  /// Whether [openTagger] works; false plays the browser.
  @override
  final bool tagsSoundEvents;

  /// The windows every tagger was given, in order.
  final List<Float32List> tagged = [];

  final double speechAbove;
  final int minSilence;

  /// When set, opening a recognizer throws it.
  final Object? failOpen;

  /// The stretches every recognizer was given, in order.
  final List<Float32List> recognized = [];

  /// The languages recognizers were told, in order.
  final List<String> languages = [];

  bool disposed = false;

  @override
  String get runsIn => 'fake';

  @override
  int get threads => 1;

  @override
  Future<SherpaRecognizer> openRecognizer(SherpaRecognizerModel model) async {
    final Object? fail = failOpen;
    if (fail != null) throw fail;
    return _FakeRecognizer(this, model);
  }

  @override
  Future<SherpaDetector> openDetector(
    String model, {
    SherpaDetectorSettings settings = const SherpaDetectorSettings(),
  }) async => _FakeDetector(
    this,
    settings.maxSpeech.inMicroseconds * 16 ~/ 1000 ~/ 512,
  );

  /// Its diarizer calls every stretch the detector would find one turn,
  /// the speakers taking turns.
  @override
  Future<SherpaDiarizer> openDiarizer({
    required String segmentation,
    required String embedding,
    SherpaDiarizerSettings settings = const SherpaDiarizerSettings(),
  }) async => _FakeDiarizer(this);

  @override
  Future<SherpaTagger> openTagger({
    required String model,
    required String labels,
  }) async {
    if (!tagsSoundEvents) throw sherpaNoTaggingInBrowser;
    return _FakeTagger(this);
  }

  /// The fake's default tagging: `Speech` as likely as the window's peak,
  /// `Silence` as likely as its absence.
  static List<SherpaEvent> _loudness(Float32List samples) {
    double peak = 0;
    for (final double s in samples) {
      peak = math.max(peak, s.abs());
    }
    final double p = math.min(1, peak);
    return [
      (name: 'Speech', probability: p),
      (name: 'Silence', probability: 1 - p),
    ]..sort(
      (SherpaEvent a, SherpaEvent b) => b.probability.compareTo(a.probability),
    );
  }

  @override
  Future<void> dispose() async {
    disposed = true;
  }
}

final class _FakeRecognizer implements SherpaRecognizer {
  _FakeRecognizer(this._engine, this._model);

  final FakeSherpaEngine _engine;
  SherpaRecognizerModel _model;

  @override
  SherpaRecognizerModel get model => _model;

  @override
  Future<SherpaRecognition> recognize(Float32List samples) async {
    _engine.recognized.add(samples);
    return _engine._recognize(_model, samples);
  }

  @override
  Future<void> setLanguage(String language) async {
    _engine.languages.add(language);
    _model = _model.withLanguage(language);
  }

  @override
  Future<void> close() async {}
}

final class _FakeDetector implements SherpaDetector {
  _FakeDetector(this._engine, this._maxWindows);

  final FakeSherpaEngine _engine;
  final int _maxWindows;
  int _windows = 0;
  int? _start;
  int _quiet = 0;
  Float32List _rest = Float32List(0);

  @override
  Future<List<SherpaSpeech>> accept(Float32List samples) async {
    final Float32List all = Float32List(_rest.length + samples.length)
      ..setAll(0, _rest)
      ..setAll(_rest.length, samples);
    final List<SherpaSpeech> found = [];
    int at = 0;
    for (; at + 512 <= all.length; at += 512) {
      double peak = 0;
      for (int i = at; i < at + 512; i++) {
        peak = math.max(peak, all[i].abs());
      }
      _window(peak > _engine.speechAbove, found);
    }
    _rest = Float32List.fromList(Float32List.sublistView(all, at));
    return found;
  }

  void _window(bool speech, List<SherpaSpeech> found) {
    final int here = _windows++;
    final int? start = _start;
    if (speech) {
      _quiet = 0;
      if (start == null) {
        _start = here;
      } else if (here + 1 - start >= _maxWindows) {
        found.add((start: start * 512, length: (here + 1 - start) * 512));
        _start = null;
      }
    } else if (start != null && ++_quiet >= _engine.minSilence) {
      final int end = here + 1 - _quiet;
      found.add((start: start * 512, length: (end - start) * 512));
      _start = null;
      _quiet = 0;
    }
  }

  @override
  Future<List<SherpaSpeech>> flush() async {
    final List<SherpaSpeech> found = [];
    final int? start = _start;
    if (start != null) {
      final int end = _windows - _quiet;
      found.add((start: start * 512, length: (end - start) * 512));
      _start = null;
    }
    return found;
  }

  @override
  Future<void> close() async {}
}

final class _FakeTagger implements SherpaTagger {
  _FakeTagger(this._engine);

  final FakeSherpaEngine _engine;

  @override
  Future<List<SherpaEvent>> tag(Float32List samples, {int top = 5}) async {
    _engine.tagged.add(samples);
    return _engine._tag(samples).take(top).toList();
  }

  @override
  Future<void> close() async {}
}

final class _FakeDiarizer implements SherpaDiarizer {
  _FakeDiarizer(this._engine);

  final FakeSherpaEngine _engine;

  @override
  Future<List<SherpaTurn>> diarize(Float32List samples) async {
    final _FakeDetector d = _FakeDetector(_engine, 1 << 30);
    final List<SherpaSpeech> found = [
      ...await d.accept(samples),
      ...await d.flush(),
    ];
    return [
      for (int i = 0; i < found.length; i++)
        (
          start: found[i].start / 16000,
          end: (found[i].start + found[i].length) / 16000,
          speaker: i % 2,
        ),
    ];
  }

  @override
  Future<void> close() async {}
}
