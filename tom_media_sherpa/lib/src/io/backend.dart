/// The isolate's side: serves the requests of `protocol.dart` with
/// sherpa-onnx's Dart API.
library;

import 'dart:isolate';
import 'dart:typed_data';

import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

import '../protocol.dart';

/// The isolate's entry: loads the bindings, answers its request port, then
/// serves until it is told to stop.
void sherpaIsolateMain(({SendPort replies, String? library}) start) {
  final SendPort replies = start.replies;
  // Bindings are per isolate; in a Flutter application the library is found
  // in the process (Apple) or by its name (Android, Linux, Windows).
  sherpa.initBindings(start.library);
  final ReceivePort requests = ReceivePort();
  final _Backend backend = _Backend();
  replies.send(requests.sendPort);
  requests.listen((Object? message) {
    final Map<Object?, Object?> m = message! as Map<Object?, Object?>;
    final String op = m['op']! as String;
    if (op == 'stop') {
      backend.freeAll();
      requests.close();
      Isolate.exit();
    }
    try {
      final Object? result = backend.serve(
        op,
        (m['args']! as Map<Object?, Object?>).cast<String, Object?>(),
      );
      replies.send({'id': m['id'], 'ok': true, 'result': result});
    } on Object catch (error) {
      replies.send({'id': m['id'], 'ok': false, 'error': '$error'});
    }
  });
}

final class _Backend {
  final Map<int, sherpa.OfflineRecognizer> _recognizers = {};
  final Map<int, _Detector> _detectors = {};
  final Map<int, sherpa.OfflineSpeakerDiarization> _diarizers = {};
  final Map<int, sherpa.AudioTagging> _taggers = {};

  Object? serve(String op, Map<String, Object?> args) {
    final int handle = args['handle']! as int;
    switch (op) {
      case SherpaOp.openRecognizer:
        _recognizers[handle] = sherpa.OfflineRecognizer(
          _config(args['model']! as Map, args['threads']! as int),
        );
        return null;
      case SherpaOp.setLanguage:
        _recognizer(
          handle,
        ).setConfig(_config(args['model']! as Map, args['threads']! as int));
        return null;
      case SherpaOp.recognize:
        return _recognize(_recognizer(handle), args['samples']! as Float32List);
      case SherpaOp.openDetector:
        _detectors[handle] = _Detector(args);
        return null;
      case SherpaOp.accept:
        return _detector(handle).accept(args['samples']! as Float32List);
      case SherpaOp.flush:
        return _detector(handle).flush();
      case SherpaOp.openDiarizer:
        _diarizers[handle] = _diarizer(args);
        return null;
      case SherpaOp.diarize:
        final sherpa.OfflineSpeakerDiarization d =
            _diarizers[handle] ?? (throw StateError('no diarizer $handle'));
        return [
          for (final sherpa.OfflineSpeakerDiarizationSegment s in d.process(
            samples: args['samples']! as Float32List,
          )) ...[s.start, s.end, s.speaker],
        ];
      case SherpaOp.openTagger:
        _taggers[handle] = sherpa.AudioTagging(
          config: sherpa.AudioTaggingConfig(
            model: sherpa.AudioTaggingModelConfig(
              ced: args['model']! as String,
              numThreads: args['threads']! as int,
              debug: false,
            ),
            labels: args['labels']! as String,
          ),
        );
        return null;
      case SherpaOp.tag:
        final sherpa.AudioTagging t =
            _taggers[handle] ?? (throw StateError('no tagger $handle'));
        final sherpa.OfflineStream stream = t.createStream();
        try {
          stream.acceptWaveform(
            samples: args['samples']! as Float32List,
            sampleRate: 16000,
          );
          return [
            for (final sherpa.AudioEvent e in t.compute(
              stream: stream,
              topK: args['top']! as int,
            )) ...[e.name, e.prob],
          ];
        } finally {
          stream.free();
        }
      case SherpaOp.close:
        _recognizers.remove(handle)?.free();
        _detectors.remove(handle)?.free();
        _diarizers.remove(handle)?.free();
        _taggers.remove(handle)?.free();
        return null;
    }
    throw ArgumentError('unknown request $op');
  }

  sherpa.OfflineRecognizer _recognizer(int handle) =>
      _recognizers[handle] ?? (throw StateError('no recognizer $handle'));

  _Detector _detector(int handle) =>
      _detectors[handle] ?? (throw StateError('no detector $handle'));

  void freeAll() {
    for (final sherpa.OfflineRecognizer r in _recognizers.values) {
      r.free();
    }
    for (final _Detector d in _detectors.values) {
      d.free();
    }
    for (final sherpa.OfflineSpeakerDiarization d in _diarizers.values) {
      d.free();
    }
    for (final sherpa.AudioTagging t in _taggers.values) {
      t.free();
    }
    _recognizers.clear();
    _detectors.clear();
    _diarizers.clear();
    _taggers.clear();
  }

  static sherpa.OfflineSpeakerDiarization _diarizer(Map<String, Object?> a) {
    final int threads = a['threads']! as int;
    final sherpa.OfflineSpeakerDiarization d = sherpa.OfflineSpeakerDiarization(
      sherpa.OfflineSpeakerDiarizationConfig(
        segmentation: sherpa.OfflineSpeakerSegmentationModelConfig(
          pyannote: sherpa.OfflineSpeakerSegmentationPyannoteModelConfig(
            model: a['segmentation']! as String,
          ),
          numThreads: threads,
          debug: false,
        ),
        embedding: sherpa.SpeakerEmbeddingExtractorConfig(
          model: a['embedding']! as String,
          numThreads: threads,
          debug: false,
        ),
        clustering: sherpa.FastClusteringConfig(
          numClusters: a['speakers']! as int,
          threshold: (a['threshold']! as num).toDouble(),
        ),
        minDurationOn: (a['minSpeech']! as num).toDouble(),
        minDurationOff: (a['minSilence']! as num).toDouble(),
      ),
    );
    return d;
  }

  static sherpa.OfflineRecognizerConfig _config(Map model, int threads) {
    final bool whisper = model['kind'] == 'whisper';
    return sherpa.OfflineRecognizerConfig(
      model: whisper
          ? sherpa.OfflineModelConfig(
              whisper: sherpa.OfflineWhisperModelConfig(
                encoder: model['encoder']! as String,
                decoder: model['decoder']! as String,
                language: model['language']! as String,
                task: 'transcribe',
                enableTokenTimestamps: true,
              ),
              tokens: model['tokens']! as String,
              numThreads: threads,
              debug: false,
            )
          : sherpa.OfflineModelConfig(
              transducer: sherpa.OfflineTransducerModelConfig(
                encoder: model['encoder']! as String,
                decoder: model['decoder']! as String,
                joiner: model['joiner']! as String,
              ),
              tokens: model['tokens']! as String,
              modelType: 'nemo_transducer',
              numThreads: threads,
              debug: false,
            ),
    );
  }

  static Map<String, Object?> _recognize(
    sherpa.OfflineRecognizer recognizer,
    Float32List samples,
  ) {
    final sherpa.OfflineStream stream = recognizer.createStream();
    try {
      stream.acceptWaveform(samples: samples, sampleRate: 16000);
      recognizer.decode(stream);
      final sherpa.OfflineRecognizerResult r = recognizer.getResult(stream);
      return {
        'text': r.text,
        'tokens': r.tokens,
        'times': r.timestamps,
        'language': sherpaLanguageCode(r.lang),
      };
    } finally {
      stream.free();
    }
  }
}

/// Silero VAD, fed in windows of 512 samples, a remainder kept for the
/// next call.
final class _Detector {
  _Detector(Map<String, Object?> args)
    : _vad = sherpa.VoiceActivityDetector(
        config: sherpa.VadModelConfig(
          sileroVad: sherpa.SileroVadModelConfig(
            model: args['model']! as String,
            threshold: (args['threshold']! as num).toDouble(),
            minSilenceDuration: (args['minSilence']! as num).toDouble(),
            minSpeechDuration: (args['minSpeech']! as num).toDouble(),
            maxSpeechDuration: (args['maxSpeech']! as num).toDouble(),
            windowSize: sherpaVadWindow,
          ),
          numThreads: 1,
          debug: false,
        ),
        // The detector keeps a stretch until it ends; the longest is cut at
        // maxSpeech, so that plus a margin is all it ever holds.
        bufferSizeInSeconds: (args['maxSpeech']! as num).toDouble() + 30,
      );

  final sherpa.VoiceActivityDetector _vad;
  Float32List _rest = Float32List(0);

  List<int> accept(Float32List samples) {
    final Float32List all = _rest.isEmpty
        ? samples
        : (Float32List(_rest.length + samples.length)
            ..setAll(0, _rest)
            ..setAll(_rest.length, samples));
    final List<int> found = [];
    int at = 0;
    for (; at + sherpaVadWindow <= all.length; at += sherpaVadWindow) {
      _vad.acceptWaveform(
        Float32List.sublistView(all, at, at + sherpaVadWindow),
      );
      _drain(found);
    }
    _rest = Float32List.fromList(Float32List.sublistView(all, at));
    return found;
  }

  List<int> flush() {
    final List<int> found = [];
    if (_rest.isNotEmpty) {
      // The last part window, padded with silence.
      _vad.acceptWaveform(Float32List(sherpaVadWindow)..setAll(0, _rest));
      _rest = Float32List(0);
      _drain(found);
    }
    _vad.flush();
    _drain(found);
    return found;
  }

  void _drain(List<int> found) {
    while (!_vad.isEmpty()) {
      final sherpa.SpeechSegment s = _vad.front();
      found
        ..add(s.start)
        ..add(s.samples.length);
      _vad.pop();
    }
  }

  void free() => _vad.free();
}
