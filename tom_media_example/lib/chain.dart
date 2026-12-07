/// The chain the example runs, each step a few calls of the modules: a
/// source's facts, sound and frame strip; its transcript by every engine
/// the platform has; its analysis; the transcript joined with the speakers.
///
/// The screen (`main.dart`) and the check (`check.dart`) both run it.
library;

import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:tom_media_analysis_dart/tom_media_analysis_dart.dart'
    show DartSignalAnalyzer;
import 'package:tom_media_analysis_sherpa/tom_media_analysis_sherpa.dart';
import 'package:tom_media_extract_platform/tom_media_extract_platform.dart'
    show PlatformMediaExtractor;
import 'package:tom_media_sherpa/tom_media_sherpa.dart'
    show sherpaNoTaggingInBrowser;
import 'package:tom_media_transcribe_android/tom_media_transcribe_android.dart';
import 'package:tom_media_transcribe_apple/tom_media_transcribe_apple.dart';
import 'package:tom_media_transcribe_sherpa/tom_media_transcribe_sherpa.dart'
    show SherpaSpeechModels, SherpaTranscriber;

import 'platform.dart';

/// What the extraction of a source gives: its facts, its sound at 16 kHz
/// mono (what every transcriber and the speech analyzers take) and, for a
/// video, a strip of frames.
final class Extraction {
  const Extraction({
    required this.source,
    required this.info,
    required this.speech,
    required this.frames,
  });

  final MediaSource source;
  final MediaInfo info;
  final Float32List speech;
  final List<MediaFrame> frames;

  /// The length of the sound read.
  Duration get length => PcmFormat.speech.durationOf(speech.length);

  /// The sound in chunks of one second, as an extractor gives them.
  Stream<AudioChunk> chunks() async* {
    for (int at = 0; at < speech.length; at += 16000) {
      yield AudioChunk(
        format: PcmFormat.speech,
        samples: Float32List.sublistView(
          speech,
          at,
          math.min(speech.length, at + 16000),
        ),
        start: PcmFormat.speech.durationOf(at),
      );
    }
  }
}

/// A transcript engine the example offers.
final class EngineOption {
  /// sherpa-onnx with [model], which the model store fetches.
  EngineOption.sherpa(MediaModel this.model)
    : id = 'sherpa:${model.id}',
      title = 'sherpa-onnx ${model.title}',
      _platform = null;

  /// A platform's own recognizer, made for a locale.
  EngineOption.platform(
    this.id,
    this.title,
    MediaTranscriber Function(String locale) create,
  ) : model = null,
      _platform = create;

  /// Short and unique: `sherpa:whisper-base`, `apple`, `android`.
  final String id;
  final String title;

  /// The model a sherpa-onnx engine needs; null for a platform recognizer.
  final MediaModel? model;

  final MediaTranscriber Function(String locale)? _platform;
}

/// One engine's answer for a recording: the transcript and the time it
/// took, or why there is none.
final class EngineResult {
  const EngineResult({
    required this.option,
    this.description,
    this.transcript,
    this.reason,
    this.elapsed = Duration.zero,
  });

  final EngineOption option;
  final TranscriberDescription? description;
  final MediaTranscript? transcript;

  /// Why there is no transcript: the engine is unavailable here, its model
  /// is not downloaded, or it failed.
  final String? reason;

  /// The time the transcript took, the model's loading not counted.
  final Duration elapsed;
}

/// What the analysis of a source gives.
final class ChainAnalysis {
  const ChainAnalysis({
    required this.signal,
    required this.speech,
    required this.turns,
    required this.events,
    this.eventsReason,
  });

  /// Levels, loudness, waveform and spectrogram, measured per channel at
  /// 48 kHz.
  final AudioAnalysis signal;

  /// The stretches of speech.
  final List<TimeSpan> speech;

  /// Who speaks when.
  final List<SpeakerTurn> turns;

  /// The kinds of sound heard, the likeliest first.
  final List<SoundEvent> events;

  /// Why no sound events are named, where they are not.
  final String? eventsReason;
}

/// The modules an application would hold: the model store, the extractor
/// and one sherpa-onnx engine every sherpa-onnx implementation shares.
final class MediaChain {
  MediaChain._(this.store, this.extractor, this.engine);

  /// Opens the store (from [mirror] where given instead of the catalogue's
  /// URLs) and starts the engine with [threads] threads.
  static Future<MediaChain> open({Uri? mirror, int threads = 2}) async =>
      MediaChain._(
        await exampleModelStore(mirror: mirror),
        PlatformMediaExtractor(),
        await SherpaEngine.start(threads: threads),
      );

  final MediaModelStore store;
  final PlatformMediaExtractor extractor;
  final SherpaEngine engine;

  /// Every engine the example knows: the three sherpa-onnx models and the
  /// two platform recognizers. Which can run here is asked of each.
  static final List<EngineOption> engines = [
    for (final MediaModel model in SherpaSpeechModels.all)
      EngineOption.sherpa(model),
    EngineOption.platform(
      'apple',
      "Apple's Speech framework",
      (String locale) => AppleTranscriber(locale: locale),
    ),
    EngineOption.platform(
      'android',
      "Android's SpeechRecognizer",
      (String locale) => AndroidTranscriber(locale: locale),
    ),
  ];

  /// The facts of [source], its sound at 16 kHz mono and, for a video,
  /// [frames] thumbnails spread over it.
  Future<Extraction> extract(
    MediaSource source, {
    int frames = 8,
    MediaProgressCallback? onProgress,
    TomCancellationToken cancel = TomCancellationToken.none,
  }) async {
    final MediaInfo info = await extractor.info(source, cancel: cancel);
    final Float32List speech = await collect(
      extractor.audio(source, onProgress: onProgress, cancel: cancel),
    );
    final List<MediaFrame> strip = info.hasVideo
        ? await extractor.thumbnails(source, count: frames, cancel: cancel)
        : const [];
    return Extraction(
      source: source,
      info: info,
      speech: speech,
      frames: strip,
    );
  }

  /// Whether [option]'s model is in the store (always true for a platform
  /// recognizer).
  Future<bool> isReady(EngineOption option) async {
    final MediaModel? model = option.model;
    return model == null || await store.find(model) != null;
  }

  /// The transcript of [extraction] by [option], in [locale] (a BCP 47
  /// tag). A sherpa-onnx model not in the store is fetched when [fetch] is
  /// true and otherwise answered as not downloaded. Every engine is told
  /// the language. The engine is disposed afterwards.
  Future<EngineResult> transcribe(
    EngineOption option,
    Extraction extraction, {
    String locale = 'en-US',
    bool fetch = false,
    void Function(ModelProgress progress)? onFetch,
    MediaProgressCallback? onProgress,
    TomCancellationToken cancel = TomCancellationToken.none,
  }) async {
    final MediaTranscriber transcriber;
    final MediaModel? model = option.model;
    if (model != null) {
      LocalModel? local = await store.find(model);
      if (local == null && !fetch) {
        return EngineResult(
          option: option,
          reason:
              'The model is not downloaded '
              '(${(model.downloadSize / 1e6).round()} MB).',
        );
      }
      local ??= await store.fetch(model, onProgress: onFetch, cancel: cancel);
      transcriber = SherpaTranscriber(
        local,
        vad: await store.fetch(sileroVad, cancel: cancel),
        engine: engine,
      );
    } else {
      transcriber = option._platform!(locale);
    }
    try {
      final MediaCapability can = await transcriber.capabilities(
        cancel: cancel,
      );
      if (!can.available) {
        return EngineResult(
          option: option,
          description: transcriber.description,
          reason: can.reason,
        );
      }
      final Stopwatch clock = Stopwatch()..start();
      final MediaTranscript transcript = await transcriber.transcribe(
        extraction.chunks(),
        language: locale,
        onProgress: onProgress,
        cancel: cancel,
      );
      return EngineResult(
        option: option,
        description: transcriber.description,
        transcript: transcript,
        elapsed: clock.elapsed,
      );
    } on MediaException catch (e) {
      return EngineResult(
        option: option,
        description: transcriber.description,
        reason: [e.message, ?e.detail].join(' '),
      );
    } finally {
      await transcriber.dispose();
    }
  }

  /// Levels, loudness, waveform and spectrogram of [extraction]'s source,
  /// read again per channel at 48 kHz (loudness is measured before any
  /// mix-down).
  Future<AudioAnalysis> levels(
    Extraction extraction, {
    TomCancellationToken cancel = TomCancellationToken.none,
  }) => DartSignalAnalyzer().analyze(
    extractor.audio(
      extraction.source,
      format: PcmFormat(
        sampleRate: 48000,
        channels: math.max(1, extraction.info.channels ?? 1),
      ),
      cancel: cancel,
    ),
  );

  /// The [levels] of [extraction]'s source;
  /// its speech stretches, who speaks when ([speakers] when the number is
  /// known) and the sound events, where the engine names them.
  Future<ChainAnalysis> analyse(
    Extraction extraction, {
    int? speakers,
    TomCancellationToken cancel = TomCancellationToken.none,
  }) async {
    final AudioAnalysis signal = await levels(extraction, cancel: cancel);

    final SherpaSpeechDetector detector = SherpaSpeechDetector(
      await store.fetch(sileroVad, cancel: cancel),
      engine: engine,
    );
    final List<TimeSpan> speech = await detector.detect(
      extraction.chunks(),
      cancel: cancel,
    );
    await detector.dispose();

    final SherpaSpeakerAnalyzer separator = SherpaSpeakerAnalyzer(
      segmentation: await store.fetch(
        SherpaAnalysisModels.speakerSegmentation,
        cancel: cancel,
      ),
      embedding: await store.fetch(
        SherpaAnalysisModels.speakerEmbedding,
        cancel: cancel,
      ),
      engine: engine,
    );
    final List<SpeakerTurn> turns = await separator.separate(
      extraction.chunks(),
      speakers: speakers,
      cancel: cancel,
    );
    await separator.dispose();

    if (!engine.tagsSoundEvents) {
      return ChainAnalysis(
        signal: signal,
        speech: speech,
        turns: turns,
        events: const [],
        eventsReason: [
          sherpaNoTaggingInBrowser.message,
          ?sherpaNoTaggingInBrowser.detail,
        ].join(' '),
      );
    }
    final SherpaSoundEventAnalyzer tagger = SherpaSoundEventAnalyzer(
      await store.fetch(SherpaAnalysisModels.cedMini, cancel: cancel),
      engine: engine,
    );
    final List<SoundEvent> events = await tagger.tag(
      extraction.chunks(),
      cancel: cancel,
    );
    await tagger.dispose();
    return ChainAnalysis(
      signal: signal,
      speech: speech,
      turns: turns,
      events: events,
    );
  }

  /// Stops the engine.
  Future<void> dispose() => engine.dispose();
}

/// The samples of [sound], one channel, collected.
Future<Float32List> collect(Stream<AudioChunk> sound) async {
  final List<Float32List> parts = [];
  await for (final AudioChunk c in sound) {
    parts.add(c.samples);
  }
  final Float32List all = Float32List(
    parts.fold<int>(0, (int n, Float32List p) => n + p.length),
  );
  int at = 0;
  for (final Float32List p in parts) {
    all.setAll(at, p);
    at += p.length;
  }
  return all;
}
