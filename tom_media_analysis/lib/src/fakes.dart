/// Analyzers that measure nothing: a test scripts what they answer.
library;

import 'package:tom_media_model/tom_media_model.dart';

import 'analyzers.dart';

/// What the fakes share: a scripted capability and a dispose flag.
abstract class _FakeAnalyzer implements MediaAnalyzer {
  _FakeAnalyzer(this.capability);

  /// What [capabilities] answers.
  MediaCapability capability;

  bool disposed = false;

  @override
  Future<MediaCapability> capabilities({
    TomCancellationToken cancel = TomCancellationToken.none,
  }) async {
    if (cancel.isCancelled) {
      throw TomOperationCancelled('capabilities', cancel.reason);
    }
    return capability;
  }

  @override
  Future<void> dispose() async {
    disposed = true;
  }

  /// Reads [sound] to its end as an analyzer would and gives its length.
  Future<Duration> _hear(
    Stream<AudioChunk> sound,
    String operation,
    MediaProgressCallback? onProgress,
    TomCancellationToken cancel,
  ) async {
    capability.ensure();
    Duration length = Duration.zero;
    await for (final AudioChunk chunk in sound) {
      if (cancel.isCancelled) {
        throw TomOperationCancelled(operation, cancel.reason);
      }
      length = chunk.end;
      onProgress?.call(MediaProgress(done: length));
    }
    if (cancel.isCancelled) {
      throw TomOperationCancelled(operation, cancel.reason);
    }
    return length;
  }
}

/// A signal analyzer for tests: it counts what it is fed and answers
/// [result] with the length it was fed.
class FakeSignalAnalyzer extends _FakeAnalyzer implements MediaSignalAnalyzer {
  FakeSignalAnalyzer({
    MediaCapability capability = const MediaCapability.available(),
    this.result = const AudioAnalysis(
      duration: Duration.zero,
      peakDbfs: -6,
      rmsDbfs: -20,
      loudness: Loudness(integrated: -23),
    ),
  }) : super(capability);

  /// The figures [finish] gives, with the duration of what was added.
  AudioAnalysis result;

  /// The chunks added, in order.
  final List<AudioChunk> added = [];

  bool finished = false;

  @override
  void add(AudioChunk chunk) {
    capability.ensure();
    if (finished) {
      throw StateError('add after finish');
    }
    if (added.isNotEmpty && chunk.format != added.first.format) {
      throw ArgumentError.value(chunk.format, 'chunk', 'the format changed');
    }
    added.add(chunk);
  }

  @override
  AudioAnalysis finish() {
    capability.ensure();
    finished = true;
    return AudioAnalysis(
      duration: added.fold(Duration.zero, (sum, c) => sum + c.duration),
      peakDbfs: result.peakDbfs,
      rmsDbfs: result.rmsDbfs,
      truePeakDbtp: result.truePeakDbtp,
      loudness: result.loudness,
      waveform: result.waveform,
      spectrogram: result.spectrogram,
    );
  }
}

/// A music analyzer for tests: it counts what it is fed and answers
/// [result] with the length it was fed.
class FakeMusicAnalyzer extends _FakeAnalyzer implements MediaMusicAnalyzer {
  FakeMusicAnalyzer({
    MediaCapability capability = const MediaCapability.available(),
    this.result = const MusicAnalysis(
      duration: Duration.zero,
      tempo: MusicTempo(bpm: 120, alternative: 60, confidence: 0.8),
      key: MusicKeyEstimate(
        key: MusicKey(0, MusicMode.major),
        alternative: MusicKey(9, MusicMode.minor),
      ),
    ),
  }) : super(capability);

  /// The figures [finish] gives, with the duration of what was added.
  MusicAnalysis result;

  /// The chunks added, in order.
  final List<AudioChunk> added = [];

  bool finished = false;

  @override
  void add(AudioChunk chunk) {
    capability.ensure();
    if (finished) {
      throw StateError('add after finish');
    }
    if (added.isNotEmpty && chunk.format != added.first.format) {
      throw ArgumentError.value(chunk.format, 'chunk', 'the format changed');
    }
    added.add(chunk);
  }

  @override
  MusicAnalysis finish() {
    capability.ensure();
    finished = true;
    return MusicAnalysis(
      duration: added.fold(Duration.zero, (sum, c) => sum + c.duration),
      tempo: result.tempo,
      key: result.key,
    );
  }
}

/// A speech detector for tests: it answers [stretches].
class FakeSpeechDetector extends _FakeAnalyzer implements MediaSpeechDetector {
  FakeSpeechDetector({
    MediaCapability capability = const MediaCapability.available(),
    this.stretches = const [],
    this.inputFormat = PcmFormat.speech,
  }) : super(capability);

  List<TimeSpan> stretches;

  @override
  PcmFormat inputFormat;

  /// The length of the sound of every [detect] call.
  final List<Duration> heard = [];

  @override
  Future<List<TimeSpan>> detect(
    Stream<AudioChunk> sound, {
    MediaProgressCallback? onProgress,
    TomCancellationToken cancel = TomCancellationToken.none,
  }) async {
    heard.add(await _hear(sound, 'detect', onProgress, cancel));
    return stretches;
  }
}

/// A speaker analyzer for tests: it answers [turns].
class FakeSpeakerAnalyzer extends _FakeAnalyzer
    implements MediaSpeakerAnalyzer {
  FakeSpeakerAnalyzer({
    MediaCapability capability = const MediaCapability.available(),
    this.turns = const [],
    this.inputFormat = PcmFormat.speech,
  }) : super(capability);

  List<SpeakerTurn> turns;

  @override
  PcmFormat inputFormat;

  /// The number of speakers given to every [separate] call.
  final List<int?> speakerCounts = [];

  @override
  Future<List<SpeakerTurn>> separate(
    Stream<AudioChunk> sound, {
    int? speakers,
    MediaProgressCallback? onProgress,
    TomCancellationToken cancel = TomCancellationToken.none,
  }) async {
    await _hear(sound, 'separate', onProgress, cancel);
    speakerCounts.add(speakers);
    return turns;
  }
}

/// A sound event analyzer for tests: it answers the first `top` of
/// [events].
class FakeSoundEventAnalyzer extends _FakeAnalyzer
    implements MediaSoundEventAnalyzer {
  FakeSoundEventAnalyzer({
    MediaCapability capability = const MediaCapability.available(),
    this.events = const [SoundEvent(name: 'Speech', probability: 0.9)],
    this.inputFormat = PcmFormat.speech,
  }) : super(capability);

  List<SoundEvent> events;

  @override
  PcmFormat inputFormat;

  @override
  Future<List<SoundEvent>> tag(
    Stream<AudioChunk> sound, {
    int top = 5,
    MediaProgressCallback? onProgress,
    TomCancellationToken cancel = TomCancellationToken.none,
  }) async {
    await _hear(sound, 'tag', onProgress, cancel);
    return events.take(top).toList();
  }
}
