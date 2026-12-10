/// The chain, each step a few calls of the API interfaces: a source's facts,
/// sound and frame strip; its transcript by every engine the host offers;
/// its analysis; the transcript joined with the speakers.
///
/// The screen and the check both run it, over the processors a host
/// started ([ChainProcessors]).
library;

import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:tom_media_analysis_dart/tom_media_analysis_dart.dart'
    show DartSignalAnalyzer;
import 'package:tom_media_analysis/tom_media_analysis.dart';
import 'package:tom_media_extract/tom_media_extract.dart' show MediaExtractor;
import 'package:tom_media_transcribe/tom_media_transcribe.dart';

import '../fixtures.dart';
import 'platform.dart';

/// The sample of the chain, `chain/speech_two.mp4`: six readers, men and
/// women in turn, reading a FLEURS passage over a test picture, 61.16 s; as a source every platform
/// opens alike (its bytes, named).
Future<MediaSource> loadChainSample() async {
  final ByteData data = await DemoFixtures.load('chain/speech_two.mp4');
  return MediaSource.bytes(
    data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    name: 'speech_two.mp4',
  );
}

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

  /// The sound in chunks of one second, as an extractor gives them, so that
  /// every engine and analyzer reads the same sound without reading the
  /// source again.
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

/// One engine's answer for a recording: the transcript and the time it
/// took, or why there is none.
final class EngineResult {
  const EngineResult({
    required this.engine,
    this.description,
    this.transcript,
    this.reason,
    this.elapsed = Duration.zero,
  });

  final ChainEngine engine;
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
    required this.music,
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

  /// The tempo and the key, each with its second candidate; null where the
  /// sound has none.
  final MusicAnalysis music;

  /// Every figure as JSON, for saving.
  Map<String, Object?> toJson() => {
    'signal': signal.toJson(),
    'speech': [for (final TimeSpan s in speech) s.toJson()],
    'turns': [for (final SpeakerTurn t in turns) t.toJson()],
    'events': [for (final SoundEvent e in events) e.toJson()],
    'eventsReason': ?eventsReason,
    'music': music.toJson(),
  };
}

/// The chain's steps over the [processors] a host started.
final class MediaChain {
  MediaChain(this.processors);

  /// What the host started; disposed by [dispose].
  final ChainProcessors processors;

  /// Every engine the host offers.
  List<ChainEngine> get engines => processors.engines;

  /// The facts of [source], its sound at 16 kHz mono and, for a video,
  /// [frames] thumbnails spread over it.
  Future<Extraction> extract(
    MediaSource source, {
    int frames = 8,
    MediaProgressCallback? onProgress,
    TomCancellationToken cancel = TomCancellationToken.none,
  }) async {
    final MediaExtractor extractor = processors.extractor;
    final MediaInfo info = await extractor.info(source, cancel: cancel);
    final Float32List speech = await collectSamples(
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

  /// Whether [engine]'s model is downloaded (always true for an engine
  /// without one).
  Future<bool> isReady(ChainEngine engine) async =>
      await engine.model?.isReady() ?? true;

  /// The transcript of [extraction] by [engine], in [locale] (a BCP 47
  /// tag). A model not downloaded is fetched when [fetch] is true, telling
  /// [onFetch] the fraction done, and otherwise answered as not downloaded.
  /// Every engine is told the language. The transcriber is disposed
  /// afterwards.
  Future<EngineResult> transcribe(
    ChainEngine engine,
    Extraction extraction, {
    String locale = 'en-US',
    bool fetch = false,
    void Function(double? fraction)? onFetch,
    MediaProgressCallback? onProgress,
    TomCancellationToken cancel = TomCancellationToken.none,
  }) async {
    final ChainModel? model = engine.model;
    if (model != null && !await model.isReady()) {
      if (!fetch) {
        return EngineResult(
          engine: engine,
          reason:
              'The model is not downloaded '
              '(${(model.downloadSize / 1e6).round()} MB).',
        );
      }
      await model.fetch(onProgress: onFetch, cancel: cancel);
    }
    final MediaTranscriber transcriber = await engine.create(locale, cancel);
    try {
      final MediaCapability can = await transcriber.capabilities(
        cancel: cancel,
      );
      if (!can.available) {
        return EngineResult(
          engine: engine,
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
        engine: engine,
        description: transcriber.description,
        transcript: transcript,
        elapsed: clock.elapsed,
      );
    } on MediaException catch (e) {
      return EngineResult(
        engine: engine,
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
    processors.extractor.audio(
      extraction.source,
      format: PcmFormat(
        sampleRate: 48000,
        channels: math.max(1, extraction.info.channels ?? 1),
      ),
      cancel: cancel,
    ),
  );

  /// The tempo and the key of [extraction]'s source, read as [levels]
  /// reads it, by the host's music analyzer.
  Future<MusicAnalysis> music(
    Extraction extraction, {
    TomCancellationToken cancel = TomCancellationToken.none,
  }) async {
    final MediaMusicAnalyzer analyzer = processors.musicAnalyzer();
    try {
      return await analyzer.analyze(
        processors.extractor.audio(
          extraction.source,
          format: PcmFormat(
            sampleRate: 48000,
            channels: math.max(1, extraction.info.channels ?? 1),
          ),
          cancel: cancel,
        ),
        cancel: cancel,
      );
    } finally {
      await analyzer.dispose();
    }
  }

  /// The [levels] and the [music] of [extraction]'s source; its speech
  /// stretches, who speaks when ([speakers] when the number is known) and
  /// the sound events, where the host's processors name them.
  Future<ChainAnalysis> analyse(
    Extraction extraction, {
    int? speakers,
    TomCancellationToken cancel = TomCancellationToken.none,
  }) async {
    final AudioAnalysis signal = await levels(extraction, cancel: cancel);
    final MusicAnalysis tempoAndKey = await music(extraction, cancel: cancel);

    final MediaSpeechDetector detector = await processors.speechDetector(
      cancel: cancel,
    );
    final List<TimeSpan> speech = await detector.detect(
      extraction.chunks(),
      cancel: cancel,
    );
    await detector.dispose();

    final MediaSpeakerAnalyzer separator = await processors.speakerAnalyzer(
      cancel: cancel,
    );
    final List<SpeakerTurn> turns = await separator.separate(
      extraction.chunks(),
      speakers: speakers,
      cancel: cancel,
    );
    await separator.dispose();

    final MediaCapability tagging = processors.soundEvents;
    if (!tagging.available) {
      return ChainAnalysis(
        signal: signal,
        speech: speech,
        turns: turns,
        events: const [],
        music: tempoAndKey,
        eventsReason: tagging.reason,
      );
    }
    final MediaSoundEventAnalyzer tagger = await processors.soundEventAnalyzer(
      cancel: cancel,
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
      music: tempoAndKey,
    );
  }

  /// The licences of the models fetched so far.
  Future<List<ChainLicence>> licences() => processors.licences();

  /// Stops the processors.
  Future<void> dispose() => processors.dispose();
}

/// The samples of [sound], one channel, collected.
Future<Float32List> collectSamples(Stream<AudioChunk> sound) async {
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
