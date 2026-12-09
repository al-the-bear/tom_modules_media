/// Generated music with a known tempo and key, for the music analyzer's
/// tests: the only music the tests use (real recordings are measured
/// outside the repository, see `doc/analysis_dart_guide.md`).
library;

import 'dart:math' as math;
import 'dart:typed_data';

/// A piece: drums (kick on 1 and 3, snare on 2 and 4, hi-hat on the
/// eighths), a bass on the root of each beat, a chord a bar following
/// I–IV–V–I (major) or i–iv–V–i (minor), a melody of the scale, ending on
/// the tonic chord. Mono, [rate] Hz, about [seconds] long.
Float32List generatePiece({
  required double bpm,
  required int tonic, // pitch class, 0 = C
  required bool minor,
  int rate = 22050,
  double seconds = 24,
  int seed = 1,
  bool drums = true,
}) {
  final math.Random rnd = math.Random(seed);
  final double beat = 60 / bpm;
  final double bar = 4 * beat;
  final int bars = math.max(4, (seconds / bar).ceil());
  final int total = ((bars + 1) * bar * rate).ceil();
  final Float64List out = Float64List(total);
  final List<int> scale = minor
      ? [0, 2, 3, 5, 7, 8, 11]
      : [0, 2, 4, 5, 7, 9, 11];
  // chord roots as scale degrees: I IV V I / i iv V i
  const List<int> progression = [0, 3, 4, 0];
  List<int> triad(int degree) => [
    for (int k = 0; k < 3; k++)
      scale[(degree + 2 * k) % 7] + 12 * ((degree + 2 * k) ~/ 7),
  ];
  double hz(int midi) => 440 * math.pow(2, (midi - 69) / 12).toDouble();

  void tone(
    double at,
    double length,
    double freq,
    double amp,
    int harmonics,
    double decay,
  ) {
    final int from = (at * rate).round();
    final int n = (length * rate).round();
    for (int i = 0; i < n && from + i < total; i++) {
      final double t = i / rate;
      final double env = math.min(1, t / 0.005) * math.exp(-t * decay);
      double s = 0;
      for (int h = 1; h <= harmonics; h++) {
        s += math.sin(2 * math.pi * freq * h * t) / h;
      }
      out[from + i] += amp * env * s;
    }
  }

  void kick(double at) {
    final int from = (at * rate).round();
    double phase = 0;
    for (int i = 0; i < 0.25 * rate && from + i < total; i++) {
      final double t = i / rate;
      final double f = 45 + 75 * math.exp(-t * 30);
      phase += 2 * math.pi * f / rate;
      out[from + i] += 0.5 * math.exp(-t * 14) * math.sin(phase);
    }
  }

  void noise(
    double at,
    double length,
    double amp,
    double decay,
    bool highPass,
  ) {
    final int from = (at * rate).round();
    double last = 0;
    for (int i = 0; i < length * rate && from + i < total; i++) {
      final double t = i / rate;
      final double w = rnd.nextDouble() * 2 - 1;
      final double v = highPass ? w - last : w;
      last = w;
      out[from + i] += amp * math.exp(-t * decay) * v;
    }
  }

  final int base = 48 + tonic; // the tonic in octave 3
  for (int b = 0; b < bars; b++) {
    final double t0 = b * bar;
    final List<int> chord = triad(progression[b % 4]);
    for (final int p in chord) {
      tone(t0, bar, hz(base + p), 0.06, 4, 0.6);
    }
    for (int q = 0; q < 4; q++) {
      final double tb = t0 + q * beat;
      tone(tb, beat * 0.9, hz(base - 12 + chord[0]), 0.16, 3, 3);
      if (drums) {
        if (q == 0 || q == 2) kick(tb);
        if (q == 1 || q == 3) {
          noise(tb, 0.15, 0.18, 25, false);
          tone(tb, 0.12, 190, 0.1, 1, 30);
        }
        noise(tb, 0.04, 0.06, 80, true);
        noise(tb + beat / 2, 0.04, 0.04, 80, true);
      }
      // melody: a chord tone on the beat, a scale step on some offbeats
      final int note = chord[rnd.nextInt(3)] + 12;
      tone(tb, beat * 0.45, hz(base + note), 0.07, 2, 4);
      if (rnd.nextBool()) {
        tone(
          tb + beat / 2,
          beat * 0.45,
          hz(base + 12 + scale[rnd.nextInt(7)]),
          0.05,
          2,
          4,
        );
      }
    }
  }
  // the final tonic chord, held for a bar
  final double tEnd = bars * bar;
  for (final int p in triad(0)) {
    tone(tEnd, bar, hz(base + p), 0.07, 4, 0.8);
  }
  tone(tEnd, bar, hz(base - 12), 0.16, 3, 1);
  // normalise to a peak of 0.8
  double peak = 0;
  for (final double v in out) {
    peak = math.max(peak, v.abs());
  }
  return Float32List.fromList([for (final double v in out) v / peak * 0.8]);
}
