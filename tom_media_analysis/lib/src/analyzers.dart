/// The analyzers: one interface per kind of analysis.
library;

import 'package:tom_media_model/tom_media_model.dart';

/// What every analyzer answers.
abstract interface class MediaAnalyzer {
  /// Whether this analysis can be done here and now; asked before anything
  /// is started.
  Future<MediaCapability> capabilities({
    TomCancellationToken cancel = TomCancellationToken.none,
  });

  /// Releases what the analyzer holds (a model).
  Future<void> dispose();
}

/// Measures the signal of a sound: levels, loudness, and its shape and
/// frequencies for display.
///
/// It is fed chunk by chunk and never holds the sound: [add] every chunk of
/// one stream in order, then [finish]. One analyzer measures one sound.
abstract interface class MediaSignalAnalyzer implements MediaAnalyzer {
  /// Takes the next chunk. Every chunk has the format of the first.
  void add(AudioChunk chunk);

  /// Ends the sound and gives its figures. Nothing can be added afterwards.
  AudioAnalysis finish();
}

/// Feeding a whole stream to a [MediaSignalAnalyzer].
extension MediaSignalAnalyzerStream on MediaSignalAnalyzer {
  /// Adds every chunk of [sound] and finishes. [onProgress] is told the
  /// time worked through; [cancel] ends it with [TomOperationCancelled].
  Future<AudioAnalysis> analyze(
    Stream<AudioChunk> sound, {
    Duration? total,
    MediaProgressCallback? onProgress,
    TomCancellationToken cancel = TomCancellationToken.none,
  }) => _feed(sound, add, finish, total, onProgress, cancel);
}

/// Estimates the tempo and the key of music.
///
/// Fed like a [MediaSignalAnalyzer]: [add] every chunk of one stream in
/// order, then [finish]. Each figure comes as two candidates, the more
/// likely first ([MusicTempo], [MusicKeyEstimate]), and is null where the
/// sound has none (speech, noise, a tone, drums without a key).
abstract interface class MediaMusicAnalyzer implements MediaAnalyzer {
  /// Takes the next chunk. Every chunk has the format of the first.
  void add(AudioChunk chunk);

  /// Ends the sound and gives its figures. Nothing can be added afterwards.
  MusicAnalysis finish();
}

/// Feeding a whole stream to a [MediaMusicAnalyzer].
extension MediaMusicAnalyzerStream on MediaMusicAnalyzer {
  /// Adds every chunk of [sound] and finishes. [onProgress] is told the
  /// time worked through; [cancel] ends it with [TomOperationCancelled].
  Future<MusicAnalysis> analyze(
    Stream<AudioChunk> sound, {
    Duration? total,
    MediaProgressCallback? onProgress,
    TomCancellationToken cancel = TomCancellationToken.none,
  }) => _feed(sound, add, finish, total, onProgress, cancel);
}

/// Adds every chunk of [sound] with [add], then gives [finish]'s result.
Future<T> _feed<T>(
  Stream<AudioChunk> sound,
  void Function(AudioChunk) add,
  T Function() finish,
  Duration? total,
  MediaProgressCallback? onProgress,
  TomCancellationToken cancel,
) async {
  await for (final AudioChunk chunk in sound) {
    if (cancel.isCancelled) {
      throw TomOperationCancelled('analyze', cancel.reason);
    }
    add(chunk);
    onProgress?.call(MediaProgress(done: chunk.end, total: total));
  }
  if (cancel.isCancelled) {
    throw TomOperationCancelled('analyze', cancel.reason);
  }
  return finish();
}

/// Finds where somebody speaks.
abstract interface class MediaSpeechDetector implements MediaAnalyzer {
  /// The format this detector takes sound in.
  PcmFormat get inputFormat;

  /// The stretches of speech in [sound], in order.
  Future<List<TimeSpan>> detect(
    Stream<AudioChunk> sound, {
    MediaProgressCallback? onProgress,
    TomCancellationToken cancel = TomCancellationToken.none,
  });
}

/// Tells speakers apart: who speaks when.
abstract interface class MediaSpeakerAnalyzer implements MediaAnalyzer {
  /// The format this analyzer takes sound in.
  PcmFormat get inputFormat;

  /// The turns of the speakers in [sound], in order. [speakers] is their
  /// number when the application knows it; null lets the analyzer decide.
  /// The whole sound is held while it works. Join the turns with a
  /// transcript by [MediaTranscript.withSpeakers].
  Future<List<SpeakerTurn>> separate(
    Stream<AudioChunk> sound, {
    int? speakers,
    MediaProgressCallback? onProgress,
    TomCancellationToken cancel = TomCancellationToken.none,
  });
}

/// Names the kinds of sound heard (speech, music, a tone).
abstract interface class MediaSoundEventAnalyzer implements MediaAnalyzer {
  /// The format this analyzer takes sound in.
  PcmFormat get inputFormat;

  /// The [top] most likely kinds of sound in [sound], the likeliest first.
  Future<List<SoundEvent>> tag(
    Stream<AudioChunk> sound, {
    int top = 5,
    MediaProgressCallback? onProgress,
    TomCancellationToken cancel = TomCancellationToken.none,
  });
}
