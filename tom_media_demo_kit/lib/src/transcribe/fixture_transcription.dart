import 'dart:math' show max;
import 'dart:typed_data';

import 'package:tom_media_transcribe/tom_media_transcribe.dart';

import 'speech_fixture.dart';

/// One fixture's transcript with how good and how fast it was: what the
/// screen shows and what the check holds to a bound.
final class FixtureTranscription {
  const FixtureTranscription({
    required this.fixture,
    required this.transcript,
    required this.wordErrorRate,
    required this.elapsed,
    required this.sound,
  });

  final SpeechFixture fixture;
  final MediaTranscript transcript;

  /// The word error rate against the fixture's reference, 0..1 (above 1
  /// when the transcript has many words more): `wordErrorRate` of
  /// `tom_media_model`.
  final double wordErrorRate;

  /// How long the transcription took.
  final Duration elapsed;

  /// How long the fixture's sound is.
  final Duration sound;

  /// The work per second of sound (the real-time factor): below 1 is faster
  /// than the sound plays. A sound of no length counts as a microsecond.
  // Why not `clamp(1, 1 << 62)`: a shift is 32-bit in JavaScript, so in a
  // browser `1 << 62` is 0 and the clamp throws.
  double get workPerSecond =>
      elapsed.inMicroseconds / max(1, sound.inMicroseconds);

  /// The number of words with a time of their own.
  int get timedWords => transcript.segments.fold<int>(
    0,
    (int n, TranscriptSegment s) => n + s.words.length,
  );

  /// The figures as the checks report them: the word error rate in percent
  /// to one decimal, the work per second to two, the milliseconds, the
  /// segments, the timed words and the language reported.
  Map<String, Object?> toReport() => {
    'wer': (wordErrorRate * 1000).round() / 10,
    'rtf': (workPerSecond * 100).round() / 100,
    'ms': elapsed.inMilliseconds,
    'segments': transcript.segments.length,
    'words': timedWords,
    'language': transcript.language,
  };
}

/// Transcribes [fixture] with [transcriber] and measures it: the word error
/// rate against the fixture's reference and the time taken. [language] is
/// passed to [MediaTranscriber.transcribe] (null: the engine detects it or
/// uses its own).
Future<FixtureTranscription> transcribeFixture(
  MediaTranscriber transcriber,
  SpeechFixture fixture, {
  String? language,
  MediaProgressCallback? onProgress,
  TomCancellationToken cancel = TomCancellationToken.none,
}) async {
  final Float32List samples = await fixture.samples();
  final String reference = await fixture.reference();
  final Stopwatch clock = Stopwatch()..start();
  final MediaTranscript transcript = await transcriber.transcribe(
    speechChunks(samples),
    language: language,
    onProgress: onProgress,
    cancel: cancel,
  );
  clock.stop();
  return FixtureTranscription(
    fixture: fixture,
    transcript: transcript,
    wordErrorRate: wordErrorRate(reference, transcript.toText()),
    elapsed: clock.elapsed,
    sound: PcmFormat.speech.durationOf(samples.length),
  );
}
