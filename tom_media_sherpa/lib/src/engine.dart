/// The sherpa-onnx engine as the Tom media packages use it: started once,
/// its calls run off the calling thread (an isolate on the native platforms,
/// a Web Worker in the browser), models opened by the paths the model store
/// gives.
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:tom_media_model/tom_media_model.dart';

import 'protocol.dart';

/// The sample rate every model of the engine takes: 16 kHz mono.
const PcmFormat sherpaFormat = PcmFormat.speech;

/// Sends one request to a backend and answers its result; a backend that
/// cannot answer throws [SherpaBackendError].
typedef SherpaSend = Future<Object?> Function(
  String op,
  Map<String, Object?> args,
);

/// What a backend reports when a call fails inside the engine.
final class SherpaBackendError implements Exception {
  const SherpaBackendError(this.message);

  final String message;

  @override
  String toString() => 'SherpaBackendError: $message';
}

/// Starts the engine on this platform; set by the plugin's registration.
typedef SherpaStarter = Future<SherpaEngine> Function({int threads});

/// The sherpa-onnx engine. Started once per application with [start]; a
/// recognizer or a detector is opened on it from model files, and every
/// call runs off the calling thread.
abstract class SherpaEngine {
  /// The engine on this platform. Registered by the plugin: the isolate on
  /// macOS, Windows, Linux, iOS and Android, the Web Worker in the browser.
  static SherpaStarter? starter;

  /// Starts the engine, once; a second call answers the same engine while it
  /// is not disposed. [threads] is the threads a model computes with (the
  /// browser has one).
  ///
  /// Throws [MediaUnavailable] where no implementation is registered or the
  /// engine cannot be loaded.
  static Future<SherpaEngine> start({int threads = 2}) {
    final Future<SherpaEngine>? running = _running;
    if (running != null) return running;
    final SherpaStarter? start = starter;
    if (start == null) {
      return Future<SherpaEngine>.error(
        const MediaUnavailable(
          'sherpa-onnx is not available on this platform.',
          detail:
              'no implementation registered (tom_media_sherpa is a '
              'plugin: run inside a Flutter application)',
        ),
      );
    }
    final Future<SherpaEngine> started = start(threads: threads);
    _running = started;
    started.ignore();
    return started.catchError((Object error) {
      _running = null;
      if (error is MediaException) throw error;
      throw MediaUnavailable('sherpa-onnx cannot be loaded.', detail: '$error');
    });
  }

  static Future<SherpaEngine>? _running;

  /// Where the engine runs: `isolate`, `web worker`, `fake`.
  String get runsIn;

  /// The threads a model computes with.
  int get threads;

  /// A recognizer of [model]: loading it takes seconds and runs off the
  /// calling thread. Throws [MediaFailed] when the files do not make a model.
  Future<SherpaRecognizer> openRecognizer(SherpaRecognizerModel model);

  /// A voice activity detector over Silero VAD's [model] file, with
  /// [settings].
  Future<SherpaDetector> openDetector(
    String model, {
    SherpaDetectorSettings settings = const SherpaDetectorSettings(),
  });

  /// Who speaks when: pyannote's [segmentation] model and a speaker
  /// [embedding] model (3D-Speaker CAM++), clustered by sherpa-onnx.
  Future<SherpaDiarizer> openDiarizer({
    required String segmentation,
    required String embedding,
    SherpaDiarizerSettings settings = const SherpaDiarizerSettings(),
  });

  /// Whether [openTagger] works here: false in the browser, where
  /// sherpa-onnx's WebAssembly build has no audio tagging.
  bool get tagsSoundEvents;

  /// Sound events: a CED [model] with its [labels] (the AudioSet class
  /// list). Throws [MediaUnavailable] where [tagsSoundEvents] is false.
  Future<SherpaTagger> openTagger({
    required String model,
    required String labels,
  });

  /// Stops the engine and frees what is open on it; [start] then starts a
  /// new one.
  Future<void> dispose();

  /// Forgets the engine [start] answers, once it is disposed.
  static void forget(SherpaEngine engine) {
    unawaited(
      _running?.then((SherpaEngine running) {
        if (identical(running, engine)) _running = null;
      }, onError: (Object _) {}),
    );
  }
}

/// A speech model as the recognizer opens it: the paths of its files.
final class SherpaRecognizerModel {
  /// Whisper: an encoder, a decoder and the tokens. [language] (an ISO 639-1
  /// code) fixes the language, empty detects it.
  const SherpaRecognizerModel.whisper({
    required this.name,
    required String encoder,
    required String decoder,
    required this.tokens,
    this.language = '',
  }) : kind = SherpaModelKind.whisper,
       _encoder = encoder,
       _decoder = decoder,
       _joiner = '';

  /// A NeMo transducer (Parakeet): an encoder, a decoder, a joiner and the
  /// tokens.
  const SherpaRecognizerModel.transducer({
    required this.name,
    required String encoder,
    required String decoder,
    required String joiner,
    required this.tokens,
  }) : kind = SherpaModelKind.nemoTransducer,
       language = '',
       _encoder = encoder,
       _decoder = decoder,
       _joiner = joiner;

  /// The model's name, as a transcript names its engine.
  final String name;
  final SherpaModelKind kind;
  final String tokens;

  /// The language Whisper is told; empty: detected.
  final String language;

  final String _encoder;
  final String _decoder;
  final String _joiner;

  String get encoder => _encoder;
  String get decoder => _decoder;
  String get joiner => _joiner;

  /// The model with Whisper told [language] (empty: detected).
  SherpaRecognizerModel withLanguage(String language) =>
      kind == SherpaModelKind.whisper
      ? SherpaRecognizerModel.whisper(
          name: name,
          encoder: encoder,
          decoder: decoder,
          tokens: tokens,
          language: language,
        )
      : this;

  Map<String, Object?> toMessage() => {
    'kind': kind.name,
    'encoder': encoder,
    'decoder': decoder,
    'joiner': joiner,
    'tokens': tokens,
    'language': language,
  };
}

enum SherpaModelKind { whisper, nemoTransducer }

/// Silero VAD's settings: what counts as speech and how long a stretch may
/// be.
final class SherpaDetectorSettings {
  const SherpaDetectorSettings({
    this.threshold = 0.5,
    this.minSilence = const Duration(milliseconds: 400),
    this.minSpeech = const Duration(milliseconds: 250),
    this.maxSpeech = const Duration(seconds: 25),
  });

  /// The probability above which a window is speech.
  final double threshold;

  /// The silence that ends a stretch.
  final Duration minSilence;

  /// The shortest stretch reported.
  final Duration minSpeech;

  /// The longest stretch: longer speech is cut.
  final Duration maxSpeech;

  Map<String, Object?> toMessage() => {
    'threshold': threshold,
    'minSilence': minSilence.inMicroseconds / 1e6,
    'minSpeech': minSpeech.inMicroseconds / 1e6,
    'maxSpeech': maxSpeech.inMicroseconds / 1e6,
  };
}

/// How speakers are told apart.
final class SherpaDiarizerSettings {
  const SherpaDiarizerSettings({
    this.speakers,
    this.threshold = 0.5,
    this.minSpeech = const Duration(milliseconds: 300),
    this.minSilence = const Duration(milliseconds: 500),
  });

  /// The number of speakers where it is known; null lets the clustering
  /// find it by [threshold].
  final int? speakers;

  /// How different two voices must be to count as two speakers; smaller
  /// gives more speakers.
  final double threshold;

  /// The shortest turn kept.
  final Duration minSpeech;

  /// The shortest pause that separates two turns of one speaker.
  final Duration minSilence;

  Map<String, Object?> toMessage() => {
    'speakers': speakers ?? -1,
    'threshold': threshold,
    'minSpeech': minSpeech.inMicroseconds / 1e6,
    'minSilence': minSilence.inMicroseconds / 1e6,
  };
}

/// A speaker's turn: its start and end in seconds, and the speaker's number.
typedef SherpaTurn = ({double start, double end, int speaker});

/// Who speaks when in a whole recording.
abstract interface class SherpaDiarizer {
  /// The turns of [samples] (16 kHz mono, the whole sound), in time order.
  Future<List<SherpaTurn>> diarize(Float32List samples);

  Future<void> close();
}

/// A sound event and how likely it is, from 0 to 1.
typedef SherpaEvent = ({String name, double probability});

/// Sound events in a stretch of sound.
abstract interface class SherpaTagger {
  /// The [top] most likely events of [samples] (16 kHz mono, at most ten
  /// seconds: CED's position table holds no more), the most likely first.
  Future<List<SherpaEvent>> tag(Float32List samples, {int top = 5});

  Future<void> close();
}

/// The reason sound events are not offered in the browser.
const MediaUnavailable sherpaNoTaggingInBrowser = MediaUnavailable(
  'Sound events are not available in the browser.',
  detail: "sherpa-onnx's WebAssembly build has no audio tagging",
);

/// What a recognizer made of a stretch of sound.
final class SherpaRecognition {
  const SherpaRecognition({
    required this.text,
    this.tokens = const [],
    this.times = const [],
    this.language = '',
  });

  final String text;

  /// The tokens, and each one's start in seconds from the stretch's start,
  /// where the model gives them ([times] is then as long as [tokens]).
  final List<String> tokens;
  final List<double> times;

  /// The language the model found (Whisper), empty where it reports none.
  final String language;
}

/// A loaded speech model.
abstract interface class SherpaRecognizer {
  SherpaRecognizerModel get model;

  /// The recognition of [samples], 16 kHz mono.
  Future<SherpaRecognition> recognize(Float32List samples);

  /// Tells Whisper [language] (empty: detect it); a transducer ignores it.
  Future<void> setLanguage(String language);

  /// Frees the model.
  Future<void> close();
}

/// Where speech was found: its first sample and its length, counted from the
/// first sample given to the detector.
typedef SherpaSpeech = ({int start, int length});

/// Silero VAD as the engine runs it: samples in, stretches of speech out.
abstract interface class SherpaDetector {
  /// Takes the next [samples] (16 kHz mono) and answers the stretches that
  /// ended in them.
  Future<List<SherpaSpeech>> accept(Float32List samples);

  /// Ends the sound and answers the stretches still open.
  Future<List<SherpaSpeech>> flush();

  Future<void> close();
}

/// An engine over a backend that takes [SherpaSend] requests: the isolate's
/// and the worker's share it.
final class SherpaChannelEngine extends SherpaEngine {
  SherpaChannelEngine({
    required SherpaSend send,
    required this.runsIn,
    required this.threads,
    required Future<void> Function() stop,
    this.tagsSoundEvents = true,
  }) : _send = send,
       _stop = stop;

  final SherpaSend _send;
  final Future<void> Function() _stop;
  int _next = 0;
  bool _disposed = false;

  @override
  final String runsIn;

  @override
  final int threads;

  @override
  final bool tagsSoundEvents;

  Future<Object?> call(String op, Map<String, Object?> args) async {
    if (_disposed) {
      throw const MediaFailed('The sherpa-onnx engine was disposed.');
    }
    try {
      return await _send(op, args);
    } on SherpaBackendError catch (e) {
      throw MediaFailed('sherpa-onnx failed.', detail: '$op: ${e.message}');
    }
  }

  @override
  Future<SherpaRecognizer> openRecognizer(SherpaRecognizerModel model) async {
    final int handle = _next++;
    try {
      await call(SherpaOp.openRecognizer, {
        'handle': handle,
        'model': model.toMessage(),
        'threads': threads,
      });
    } on MediaFailed catch (e) {
      throw MediaFailed('${model.name} cannot be loaded.', detail: e.detail);
    }
    return _ChannelRecognizer(this, handle, model);
  }

  @override
  Future<SherpaDetector> openDetector(
    String model, {
    SherpaDetectorSettings settings = const SherpaDetectorSettings(),
  }) async {
    final int handle = _next++;
    await call(SherpaOp.openDetector, {
      'handle': handle,
      'model': model,
      ...settings.toMessage(),
    });
    return _ChannelDetector(this, handle);
  }

  @override
  Future<SherpaDiarizer> openDiarizer({
    required String segmentation,
    required String embedding,
    SherpaDiarizerSettings settings = const SherpaDiarizerSettings(),
  }) async {
    final int handle = _next++;
    await call(SherpaOp.openDiarizer, {
      'handle': handle,
      'segmentation': segmentation,
      'embedding': embedding,
      'threads': threads,
      ...settings.toMessage(),
    });
    return _ChannelDiarizer(this, handle);
  }

  @override
  Future<SherpaTagger> openTagger({
    required String model,
    required String labels,
  }) async {
    if (!tagsSoundEvents) throw sherpaNoTaggingInBrowser;
    final int handle = _next++;
    try {
      await call(SherpaOp.openTagger, {
        'handle': handle,
        'model': model,
        'labels': labels,
        'threads': threads,
      });
    } on MediaFailed catch (e) {
      throw MediaFailed('CED cannot be loaded.', detail: e.detail);
    }
    return _ChannelTagger(this, handle);
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    SherpaEngine.forget(this);
    await _stop();
  }
}

final class _ChannelRecognizer implements SherpaRecognizer {
  _ChannelRecognizer(this._engine, this._handle, this._model);

  final SherpaChannelEngine _engine;
  final int _handle;
  SherpaRecognizerModel _model;

  @override
  SherpaRecognizerModel get model => _model;

  @override
  Future<SherpaRecognition> recognize(Float32List samples) async {
    final Object? result = await _engine.call(SherpaOp.recognize, {
      'handle': _handle,
      'samples': samples,
    });
    return recognitionFromMessage(result);
  }

  @override
  Future<void> setLanguage(String language) async {
    if (language == _model.language) return;
    final SherpaRecognizerModel next = _model.withLanguage(language);
    await _engine.call(SherpaOp.setLanguage, {
      'handle': _handle,
      'model': next.toMessage(),
      'threads': _engine.threads,
    });
    _model = next;
  }

  @override
  Future<void> close() => _engine.call(SherpaOp.close, {'handle': _handle});
}

final class _ChannelDetector implements SherpaDetector {
  _ChannelDetector(this._engine, this._handle);

  final SherpaChannelEngine _engine;
  final int _handle;

  @override
  Future<List<SherpaSpeech>> accept(Float32List samples) async =>
      speechFromMessage(
        await _engine.call(SherpaOp.accept, {
          'handle': _handle,
          'samples': samples,
        }),
      );

  @override
  Future<List<SherpaSpeech>> flush() async => speechFromMessage(
    await _engine.call(SherpaOp.flush, {'handle': _handle}),
  );

  @override
  Future<void> close() => _engine.call(SherpaOp.close, {'handle': _handle});
}

final class _ChannelTagger implements SherpaTagger {
  _ChannelTagger(this._engine, this._handle);

  final SherpaChannelEngine _engine;
  final int _handle;

  @override
  Future<List<SherpaEvent>> tag(Float32List samples, {int top = 5}) async =>
      eventsFromMessage(
        await _engine.call(SherpaOp.tag, {
          'handle': _handle,
          'samples': samples,
          'top': top,
        }),
      );

  @override
  Future<void> close() => _engine.call(SherpaOp.close, {'handle': _handle});
}

final class _ChannelDiarizer implements SherpaDiarizer {
  _ChannelDiarizer(this._engine, this._handle);

  final SherpaChannelEngine _engine;
  final int _handle;

  @override
  Future<List<SherpaTurn>> diarize(Float32List samples) async =>
      turnsFromMessage(
        await _engine.call(SherpaOp.diarize, {
          'handle': _handle,
          'samples': samples,
        }),
      );

  @override
  Future<void> close() => _engine.call(SherpaOp.close, {'handle': _handle});
}
