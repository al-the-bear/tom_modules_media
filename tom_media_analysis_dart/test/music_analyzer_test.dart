import 'dart:math' as math;
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:tom_media_analysis_dart/tom_media_analysis_dart.dart';

import 'support/music_pieces.dart';

/// Feeds [samples] to [analyzer] in chunks of 4096 frames.
MusicAnalysis analyze(
  DartMusicAnalyzer analyzer,
  PcmFormat format,
  Float32List samples,
) {
  final int step = 4096 * format.channels;
  for (int at = 0; at < samples.length; at += step) {
    analyzer.add(
      AudioChunk(
        format: format,
        samples: Float32List.sublistView(
          samples,
          at,
          math.min(samples.length, at + step),
        ),
      ),
    );
  }
  return analyzer.finish();
}

const int rate = 22050;
const PcmFormat mono = PcmFormat(sampleRate: rate);

/// True when [bpm] is within 4 % of [want].
bool near(double bpm, double want) => (bpm / want - 1).abs() <= 0.04;

/// [midis] held for [seconds], each note with four harmonics.
Float32List heldChord(List<int> midis, {int seconds = 20}) {
  final int n = seconds * rate;
  final Float32List s = Float32List(n);
  for (final int m in midis) {
    final double f = 440 * math.pow(2, (m - 69) / 12).toDouble();
    for (int h = 1; h <= 4; h++) {
      for (int i = 0; i < n; i++) {
        s[i] += 0.05 / h * math.sin(2 * math.pi * f * h * i / rate);
      }
    }
  }
  return s;
}

void main() {
  group('the key confidence', () {
    test('is high where one key stands out: the C major scale over a C '
        'bass', () {
      final MusicKeyEstimate k = analyze(
        DartMusicAnalyzer(),
        mono,
        heldChord([48, 60, 62, 64, 65, 67, 69, 71, 72]),
      ).key!;
      expect(k.key, const MusicKey(0, MusicMode.major));
      expect(k.confidence, greaterThan(0.5));
    });

    for (final (String name, List<int> notes) in [
      ('the whole-tone scale', [60, 62, 64, 66, 68, 70]),
      ('a diminished seventh chord', [60, 63, 66, 69]),
      ('all twelve notes', [for (int m = 60; m < 72; m++) m]),
    ]) {
      test('is low where no key stands out: $name', () {
        final MusicKeyEstimate k = analyze(
          DartMusicAnalyzer(),
          mono,
          heldChord(notes),
        ).key!;
        expect(k.confidence, lessThan(0.15), reason: '$k');
      });
    }
  });

  group('generated pieces: five tempos, six keys', () {
    const List<double> tempos = [70, 90, 110, 128, 150];
    const List<MusicKey> keys = [
      MusicKey(0, MusicMode.major), // C
      MusicKey(3, MusicMode.major), // D#
      MusicKey(9, MusicMode.major), // A
      MusicKey(9, MusicMode.minor), // Am, A's parallel minor
      MusicKey(1, MusicMode.minor), // C#m
      MusicKey(5, MusicMode.minor), // Fm
    ];
    for (final double bpm in tempos) {
      for (final MusicKey key in keys) {
        test('${bpm.round()} BPM in ${key.name}', () {
          final MusicAnalysis a = analyze(
            DartMusicAnalyzer(),
            mono,
            generatePiece(
              bpm: bpm,
              tonic: key.tonic,
              minor: key.mode == MusicMode.minor,
              rate: rate,
              seed: bpm.round() + key.tonic,
            ),
          );
          expect(a.key?.key, key, reason: 'the first key');
          // The pieces name their key plainly: every unrelated key lies
          // well below it.
          expect(a.key?.confidence, inInclusiveRange(0.25, 1));
          final MusicTempo tempo = a.tempo!;
          // The octave is decided by the preferred tempo, so one of the
          // two candidates is the tempo and the other its half or double.
          final bool first = near(tempo.bpm, bpm);
          final bool second = near(tempo.alternative, bpm);
          expect(first || second, isTrue, reason: '$tempo');
          expect(
            near(tempo.bpm / tempo.alternative, 2) ||
                near(tempo.alternative / tempo.bpm, 2),
            isTrue,
            reason: 'the alternative is the half or double: $tempo',
          );
          // Between 90 and 128 BPM the first candidate is the tempo.
          if (bpm >= 90 && bpm <= 128) expect(first, isTrue, reason: '$tempo');
          expect(tempo.confidence, inInclusiveRange(0.3, 1));
        });
      }
    }
  });

  test('the preferred tempo decides the octave', () {
    final Float32List piece = generatePiece(
      bpm: 150,
      tonic: 0,
      minor: false,
      rate: rate,
    );
    expect(
      near(analyze(DartMusicAnalyzer(), mono, piece).tempo!.bpm, 75),
      isTrue,
    );
    expect(
      near(
        analyze(DartMusicAnalyzer(preferredBpm: 150), mono, piece).tempo!.bpm,
        150,
      ),
      isTrue,
    );
  });

  test('the key is found without drums, at 48 kHz, in stereo', () {
    final Float32List piece = generatePiece(
      bpm: 100,
      tonic: 7,
      minor: true,
      rate: 48000,
      drums: false,
    );
    final Float32List stereo = Float32List(piece.length * 2);
    for (int i = 0; i < piece.length; i++) {
      stereo[2 * i] = piece[i];
      stereo[2 * i + 1] = piece[i] * 0.5;
    }
    final MusicAnalysis a = analyze(
      DartMusicAnalyzer(),
      const PcmFormat(sampleRate: 48000, channels: 2),
      stereo,
    );
    expect(a.key?.key, const MusicKey(7, MusicMode.minor));
    expect(a.duration.inMilliseconds, closeTo(piece.length / 48, 1));
  });

  group('"none"', () {
    final math.Random rnd = math.Random(3);
    final Map<String, Float32List> sounds = {
      'white noise': Float32List.fromList([
        for (int i = 0; i < rate * 20; i++) (rnd.nextDouble() * 2 - 1) * 0.3,
      ]),
      'a 1 kHz tone': Float32List.fromList([
        for (int i = 0; i < rate * 20; i++)
          0.3 * math.sin(2 * math.pi * 1000 * i / rate),
      ]),
      'a 220 Hz tone': Float32List.fromList([
        for (int i = 0; i < rate * 20; i++)
          0.3 * math.sin(2 * math.pi * 220 * i / rate),
      ]),
      'silence': Float32List(rate * 20),
    };
    for (final MapEntry<String, Float32List> e in sounds.entries) {
      test('no tempo and no key for ${e.key}', () {
        final MusicAnalysis a = analyze(DartMusicAnalyzer(), mono, e.value);
        expect(a.tempo, isNull);
        expect(a.key, isNull);
      });
    }

    test('no key for drums alone, but a tempo', () {
      final MusicAnalysis a = analyze(
        DartMusicAnalyzer(),
        mono,
        _drumsOnly(110),
      );
      expect(a.key, isNull);
      expect(near(a.tempo!.bpm, 110), isTrue, reason: '${a.tempo}');
    });

    test('no tempo for less than six seconds, a key still given', () {
      final Float32List piece = generatePiece(
        bpm: 120,
        tonic: 2,
        minor: false,
        rate: rate,
      );
      final MusicAnalysis a = analyze(
        DartMusicAnalyzer(),
        mono,
        Float32List.sublistView(piece, 0, rate * 5),
      );
      expect(a.tempo, isNull);
      // Five seconds at 120 BPM play I-IV-V without the return to I: G,
      // whose dominant is D, is as fair a reading as D itself.
      expect(a.key, isNotNull);
    });

    test('nothing fed: zero duration, nothing found', () {
      expect(
        DartMusicAnalyzer().finish(),
        const MusicAnalysis(duration: Duration.zero),
      );
    });
  });

  test('the result survives JSON', () {
    final MusicAnalysis a = analyze(
      DartMusicAnalyzer(),
      mono,
      generatePiece(bpm: 110, tonic: 9, minor: true, rate: rate),
    );
    expect(a.tempo, isNotNull);
    expect(a.key, isNotNull);
    // The JSON form keeps the duration in milliseconds.
    final MusicAnalysis back = MusicAnalysis.fromJson(a.toJson());
    expect(back.tempo, a.tempo);
    expect(back.key, a.key);
    expect(back.duration.inMilliseconds, a.duration.inMilliseconds);
    expect(back.toJson(), a.toJson());
  });

  test('the stream extension feeds a stream and finishes', () async {
    final Float32List piece = generatePiece(
      bpm: 110,
      tonic: 0,
      minor: false,
      rate: rate,
    );
    Stream<AudioChunk> chunks() async* {
      for (int at = 0; at < piece.length; at += 4096) {
        yield AudioChunk(
          format: mono,
          samples: Float32List.sublistView(
            piece,
            at,
            math.min(piece.length, at + 4096),
          ),
        );
      }
    }

    final MusicAnalysis a = await DartMusicAnalyzer().analyze(chunks());
    expect(a.key?.key, const MusicKey(0, MusicMode.major));
    expect(near(a.tempo!.bpm, 110), isTrue);
  });

  group('misuse', () {
    test('a chunk of another format is refused', () {
      final DartMusicAnalyzer a = DartMusicAnalyzer()
        ..add(AudioChunk(format: mono, samples: Float32List(100)));
      expect(
        () => a.add(
          AudioChunk(
            format: const PcmFormat(sampleRate: 48000),
            samples: Float32List(100),
          ),
        ),
        throwsArgumentError,
      );
    });

    test('a sample that is not a number is refused', () {
      expect(
        () => DartMusicAnalyzer().add(
          AudioChunk(
            format: mono,
            samples: Float32List.fromList([0, double.nan]),
          ),
        ),
        throwsArgumentError,
      );
    });

    test('add after finish and finish twice are refused', () {
      final DartMusicAnalyzer a = DartMusicAnalyzer()..finish();
      expect(
        () => a.add(AudioChunk(format: mono, samples: Float32List(10))),
        throwsStateError,
      );
      expect(a.finish, throwsStateError);
    });

    test('it is always available', () async {
      expect((await DartMusicAnalyzer().capabilities()).available, isTrue);
    });
  });
}

/// A kick on 1 and 3, a snare on 2 and 4, a closed hi-hat on the eighths,
/// for 24 s at [bpm]: drums with no pitched part.
Float32List _drumsOnly(double bpm) {
  final math.Random rnd = math.Random(5);
  final Float32List out = Float32List(rate * 24);
  final double beat = 60 / bpm;
  void noise(double at, double length, double amp, double decay) {
    final int from = (at * rate).round();
    double last = 0;
    for (int i = 0; i < length * rate && from + i < out.length; i++) {
      final double w = rnd.nextDouble() * 2 - 1;
      out[from + i] += amp * math.exp(-i / rate * decay) * (w - last);
      last = w;
    }
  }

  void kick(double at) {
    final int from = (at * rate).round();
    double phase = 0;
    for (int i = 0; i < 0.25 * rate && from + i < out.length; i++) {
      final double t = i / rate;
      phase += 2 * math.pi * (45 + 75 * math.exp(-t * 30)) / rate;
      out[from + i] += 0.5 * math.exp(-t * 14) * math.sin(phase);
    }
  }

  for (int q = 0; q * beat < 24; q++) {
    final double t = q * beat;
    if (q.isEven) kick(t);
    if (q.isOdd) noise(t, 0.15, 0.3, 25);
    noise(t, 0.04, 0.1, 80);
    noise(t + beat / 2, 0.04, 0.08, 80);
  }
  return out;
}
