/// Long sound cut into stretches of speech, each with a margin of sound on
/// both sides, as a recognizer or an analyzer takes them.
library;

import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:tom_media_model/tom_media_model.dart';

import 'engine.dart';
import 'level.dart';

/// A stretch of speech: where it is in the sound and its samples, 16 kHz
/// mono, with the margins.
final class SpeechStretch {
  const SpeechStretch({
    required this.start,
    required this.end,
    required this.samples,
  });

  final Duration start;
  final Duration end;
  final Float32List samples;

  @override
  String toString() => 'SpeechStretch($start – $end)';
}

/// Cuts sound into stretches of speech with Silero VAD: the level evened
/// first ([LevelEvener]), each stretch widened by [margin] on both sides
/// (the detector reports speech a little late and stops a little early;
/// the margin keeps first and last syllables), none longer than the
/// detector's `maxSpeech` plus the margins.
final class SpeechStretcher {
  SpeechStretcher(
    this.detector, {
    this.margin = const Duration(milliseconds: 250),
    this.evenLevel = true,
    Duration maxSpeech = const Duration(seconds: 25),
  }) : _keep = sherpaFormat.framesIn(
         maxSpeech + const Duration(seconds: 3) + margin * 2,
       );

  final SherpaDetector detector;
  final Duration margin;
  final bool evenLevel;

  /// How much sound before the newest sample a stretch may still need.
  final int _keep;

  /// The stretches of [sound] (16 kHz mono), as they end. [onProgress] is
  /// told the time of sound read; [cancel] stops it with
  /// [TomOperationCancelled].
  Stream<SpeechStretch> stretches(
    Stream<AudioChunk> sound, {
    void Function(Duration read)? onProgress,
    TomCancellationToken cancel = TomCancellationToken.none,
  }) async* {
    final LevelEvener evener = LevelEvener();
    final int pad = sherpaFormat.framesIn(margin);
    // The sound kept: samples from [base] on.
    Float32List kept = Float32List(0);
    int base = 0;
    int read = 0;
    final List<SherpaSpeech> waiting = [];

    SpeechStretch cut(SherpaSpeech s, int available) {
      final int from = math.max(0, s.start - pad);
      final int to = math.min(available, s.start + s.length + pad);
      final int a = math.max(from, base) - base;
      final int b = math.max(to, base) - base;
      return SpeechStretch(
        start: sherpaFormat.durationOf(from),
        end: sherpaFormat.durationOf(to),
        samples: Float32List.fromList(Float32List.sublistView(kept, a, b)),
      );
    }

    Iterable<SpeechStretch> ready(int available, {required bool end}) sync* {
      while (waiting.isNotEmpty &&
          (end ||
              waiting.first.start + waiting.first.length + pad <= available)) {
        yield cut(waiting.removeAt(0), available);
      }
    }

    await for (final AudioChunk chunk in sound) {
      if (cancel.isCancelled) {
        throw TomOperationCancelled('speech detection', cancel.reason);
      }
      if (chunk.format != sherpaFormat) {
        throw MediaUnsupported(
          'The voice detector takes 16 kHz mono sound.',
          detail:
              'got ${chunk.format.sampleRate} Hz, '
              '${chunk.format.channels} channels',
        );
      }
      final Float32List samples = chunk.samples;
      kept = Float32List(kept.length + samples.length)
        ..setAll(0, kept)
        ..setAll(kept.length, samples);
      read += samples.length;
      waiting.addAll(
        await detector.accept(evenLevel ? evener.process(samples) : samples),
      );
      yield* Stream.fromIterable(ready(read, end: false));
      // Drop sound no stretch can need any more.
      final int needFrom = waiting.isEmpty
          ? read - _keep
          : math.min(read - _keep, waiting.first.start - pad);
      if (needFrom - base > sherpaFormat.sampleRate * 10) {
        kept = Float32List.fromList(
          Float32List.sublistView(kept, needFrom - base),
        );
        base = needFrom;
      }
      onProgress?.call(sherpaFormat.durationOf(read));
    }
    if (cancel.isCancelled) {
      throw TomOperationCancelled('speech detection', cancel.reason);
    }
    waiting.addAll(await detector.flush());
    yield* Stream.fromIterable(ready(read, end: true));
  }
}
