/// Tempo and key of music, in pure Dart.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:fftea/fftea.dart';
import 'package:tom_media_analysis/tom_media_analysis.dart';

/// The tempo and the key of a sound fed chunk by chunk
/// ([MediaMusicAnalyzer]), each as two candidates.
///
/// **How good it is.** Measured on 354 real loops, songs and kit mixes, the
/// first tempo is right (±4 %) 62 % of the time and the first or its
/// alternative (the half or double) 89 %; 11 get no tempo. The octave of a
/// tempo is not decided by the onset pattern, only by a preference for
/// tempos near [preferredBpm]. The key is right on 12 of 18 kit mixes and
/// on 52 of 137 single loops (25 get none), the first or the second choice
/// on 14 of 18 and 66 of 137; the misses are near keys (a fifth, the chord
/// a whole step below the tonic, the other mode). Show both candidates.
/// The key's confidence separates right first answers from wrong ones:
/// at 0.45 or more 26 of 36 were right, below 42 of 99.
///
/// **Tempo.** The onset strength (the rise of the log spectrum in 24 bands
/// from 30 Hz to 8 kHz, about 86 values a second) is autocorrelated in
/// 12-second windows; a beat's period is the lag whose multiples repeat
/// most, weighted towards [preferredBpm], among those that divide the bar
/// (the strongest repetition between 1.2 and 6 s) into whole beats. No
/// tempo for less than six
/// seconds, or where the pattern hardly repeats (speech, noise, a held
/// tone, silence).
///
/// **Key.** A chroma of the sound decimated to about 11 kHz (a long FFT,
/// spectral peaks above their local floor, the tuning found and folded),
/// correlated with the EDMA key profiles (Faraldo, Jordà and Herrera,
/// 2017), the tonic helped by the bass
/// below 200 Hz. Its confidence is one minus the best score of a key
/// unrelated to it (not its fifths, relative or parallel key) over its own.
/// No key where the spectrum is not tonal: drums, speech, noise, a single
/// tone.
///
/// The sound is mixed to mono; any sample rate is taken. Memory grows by
/// one number per 12 ms of sound (the onset strength), about 2 MB an hour.
final class DartMusicAnalyzer implements MediaMusicAnalyzer {
  DartMusicAnalyzer({this.preferredBpm = 110})
    : assert(preferredBpm >= 40 && preferredBpm <= 240);

  /// The tempo the octave is resolved towards: of a tempo and its half or
  /// double, the one nearer this (on a log scale, an octave wide) wins
  /// where the beat's repetition alone does not decide. 110 suits most
  /// popular music; a library of slow loops is served better by 100.
  final double preferredBpm;

  PcmFormat? _format;
  _Onsets? _onsets;
  _Chroma? _chroma;
  int _frames = 0;
  bool _finished = false;

  @override
  Future<MediaCapability> capabilities({
    TomCancellationToken cancel = TomCancellationToken.none,
  }) async => const MediaCapability.available();

  @override
  void add(AudioChunk chunk) {
    if (_finished) throw StateError('add after finish');
    final PcmFormat format = _format ??= _start(chunk.format);
    if (chunk.format != format) {
      throw ArgumentError.value(
        chunk.format,
        'chunk.format',
        'differs from the first chunk\'s $format',
      );
    }
    final Float32List samples = chunk.samples;
    final int channels = format.channels;
    final _Onsets onsets = _onsets!;
    final _Chroma chroma = _chroma!;
    for (int at = 0; at < samples.length; at += channels) {
      double sum = 0;
      for (int c = 0; c < channels; c++) {
        final double x = samples[at + c];
        if (!x.isFinite) {
          throw ArgumentError.value(
            x,
            'chunk.samples',
            'sample ${at ~/ channels} of the chunk at ${chunk.start} '
                'is not a number',
          );
        }
        sum += x;
      }
      final double mono = sum / channels;
      onsets.add(mono);
      chroma.add(mono);
    }
    _frames += samples.length ~/ channels;
  }

  PcmFormat _start(PcmFormat format) {
    _onsets = _Onsets(format.sampleRate);
    _chroma = _Chroma(format.sampleRate);
    return format;
  }

  @override
  MusicAnalysis finish() {
    if (_finished) throw StateError('finish called twice');
    _finished = true;
    final PcmFormat? format = _format;
    if (format == null) return const MusicAnalysis(duration: Duration.zero);
    return MusicAnalysis(
      duration: format.durationOf(_frames),
      tempo: _tempo(_onsets!),
      key: _key(_chroma!),
    );
  }

  @override
  Future<void> dispose() async {}

  MusicTempo? _tempo(_Onsets onsets) {
    final double fps = onsets.fps;
    final List<double> env = onsets.strength;
    if (env.length < fps * 6) return null;
    double envMean = 0;
    for (final double v in env) {
      envMean += v;
    }
    envMean /= env.length;
    // Next to nothing rises: a held tone, silence.
    if (envMean < 0.05) return null;
    // Up to 6 s: room for a bar of slow music.
    final int maxLag = (fps * 6).ceil();
    final Float64List r = _meanAcf(env, fps, maxLag);
    final int minLag = (fps * 60 / 240).floor();
    final int topLag = (fps * 60 / 40).ceil();
    final int combReach = (fps * 2).ceil();
    final double bar = _barLag(r, fps);
    double best = -1;
    int bestLag = 0;
    double plain = -1;
    int plainLag = 0;
    for (int lag = minLag; lag <= topLag; lag++) {
      if (r[lag] < r[lag - 1] || r[lag] < r[lag + 1]) continue;
      // A beat's period repeats at its multiples; an eighth's only at every
      // other one. Summing the multiples picks the family of the beat.
      double comb = 0;
      for (int m = 1; m <= 4 && m * lag <= combReach; m++) {
        comb += r[m * lag] / m;
      }
      final double bpm = 60 * fps / lag;
      final double octaves = math.log(bpm / preferredBpm) / math.ln2;
      final double prior = math.exp(-0.5 * math.pow(octaves / 0.9, 2));
      final double score = comb * prior;
      if (score > plain) {
        plain = score;
        plainLag = lag;
      }
      // A bar holds a whole number of beats: 2, 3, 4, 6, 8, 12 or 16. A
      // dotted-eighth pulse (the 3+3+2 of a hip-hop or reggae pattern, read
      // as 4/3 of the tempo) does not divide it, and loses here.
      double fit = 1;
      if (bar > 0) {
        double off = double.infinity;
        for (final int n in const [2, 3, 4, 6, 8, 12, 16]) {
          off = math.min(off, (bar / n - lag).abs());
        }
        fit = 0.3 + 0.7 * math.exp(-0.5 * off * off);
      }
      if (score * fit > best) {
        best = score * fit;
        bestLag = lag;
      }
    }
    if (bestLag == 0) return null;
    double mean = 0;
    for (int lag = minLag; lag <= topLag; lag++) {
      mean += r[lag];
    }
    mean /= topLag - minLag + 1;
    // The beat's repetition must stand out of the autocorrelation: speech
    // and noise stay within 0.06 of its mean, music lies well above.
    // (Judged at the beat chosen without the bar, so that whether there is
    // a beat does not depend on which reading of it wins.)
    if (r[plainLag] - mean < 0.08) return null;
    final double a = r[bestLag - 1];
    final double b = r[bestLag];
    final double c = r[bestLag + 1];
    final double d = a - 2 * b + c;
    final double shift = d == 0 ? 0 : (0.5 * (a - c) / d).clamp(-0.5, 0.5);
    final double lag = bestLag + shift;
    final double bpm = 60 * fps / lag;
    // The other reading: the double or the half, whichever repeats more.
    final double half = bpm / 2;
    final double twice = bpm * 2;
    final double atHalf = half >= 40 ? _peakNear(r, 2 * lag) : -1;
    final double atTwice = twice <= 240 ? _peakNear(r, lag / 2) : -1;
    return MusicTempo(
      bpm: bpm,
      alternative: atTwice > atHalf ? twice : half,
      confidence: b.clamp(0.0, 1.0),
    );
  }

  MusicKeyEstimate? _key(_Chroma chroma) {
    if (chroma.transforms == 0) return null;
    final Float64List total = Float64List(120);
    for (int i = 0; i < 120; i++) {
      total[i] = chroma.bass[i] + chroma.treble[i];
    }
    final ({int offset, Float64List chroma}) folded = _fold(total, null);
    final Float64List pitches = folded.chroma;
    final double most = pitches.reduce(math.max);
    if (most <= 0) return null;
    // Tonal sound sits on semitones; noise and speech spread between them.
    double within = 0;
    double all = 0;
    for (int i = 0; i < 120; i++) {
      final int rel = ((i - folded.offset) % 120 + 120) % 120;
      final int distance = (rel - ((rel + 5) ~/ 10) * 10).abs();
      all += total[i];
      if (distance <= 2) within += total[i];
    }
    final double tonalness = chroma.tonalnessSum / chroma.transforms;
    final int sounding = pitches.where((double v) => v >= 0.25 * most).length;
    if (all <= 0 || within / all < 0.7 || tonalness < 0.12 || sounding < 2) {
      return null;
    }
    final Float64List scores = Float64List(24);
    for (int t = 0; t < 12; t++) {
      final List<double> rotated = [
        for (int i = 0; i < 12; i++) pitches[(i + t) % 12],
      ];
      scores[t] = _correlation(rotated, _major);
      scores[12 + t] = _correlation(rotated, _minor);
    }
    // The tonic sounds in the bass more than any other note.
    final Float64List bass = _fold(chroma.bass, folded.offset).chroma;
    final double bassMost = bass.reduce(math.max);
    if (bassMost > 0) {
      for (int k = 0; k < 24; k++) {
        scores[k] += 0.3 * bass[k % 12] / bassMost;
      }
    }
    int first = 0;
    for (int k = 1; k < 24; k++) {
      if (scores[k] > scores[first]) first = k;
    }
    int second = first == 0 ? 1 : 0;
    for (int k = 0; k < 24; k++) {
      if (k != first && scores[k] > scores[second]) second = k;
    }
    MusicKey keyOf(int k) =>
        MusicKey(k % 12, k >= 12 ? MusicMode.minor : MusicMode.major);
    return MusicKeyEstimate(
      key: keyOf(first),
      alternative: keyOf(second),
      confidence: _keyConfidence(scores, first),
    );
  }
}

/// How far the key [first] stands above every key unrelated to it: one
/// minus the best unrelated score over the winner's, 0 to 1. Related, and
/// left out, are the key itself, its two fifths in the same mode, its
/// relative and its parallel key: telling those apart is the second
/// choice's job, not the confidence's.
double _keyConfidence(Float64List scores, int first) {
  final int tonic = first % 12;
  final bool minor = first >= 12;
  final int mode = minor ? 12 : 0;
  final Set<int> related = {
    first,
    (tonic + 7) % 12 + mode,
    (tonic + 5) % 12 + mode,
    minor ? (tonic + 3) % 12 : (tonic + 9) % 12 + 12,
    tonic + (minor ? 0 : 12),
  };
  double unrelated = double.negativeInfinity;
  for (int k = 0; k < 24; k++) {
    if (!related.contains(k) && scores[k] > unrelated) unrelated = scores[k];
  }
  if (scores[first] <= 0) return 0;
  return (1 - unrelated / scores[first]).clamp(0.0, 1.0);
}

// The EDMA key profiles of Faraldo, Jordà and Herrera ("A multi-profile
// method for key estimation in EDM", AES 2017): weights per degree from the
// tonic, chromatic upwards. Unlike profiles from classical corpora, the
// minor profile weights the flat seventh above the leading tone, so a modal
// minor loop is not read as the major key a whole step below.
const List<double> _major = [
  1.00, .29, .50, .40, .60, .56, .32, .80, .31, .45, .42, .39, //
];
const List<double> _minor = [
  1.00, .31, .44, .58, .33, .49, .29, .78, .43, .29, .53, .32, //
];

double _correlation(List<double> x, List<double> y) {
  double mx = 0;
  double my = 0;
  for (int i = 0; i < 12; i++) {
    mx += x[i];
    my += y[i];
  }
  mx /= 12;
  my /= 12;
  double sxy = 0;
  double sxx = 0;
  double syy = 0;
  for (int i = 0; i < 12; i++) {
    sxy += (x[i] - mx) * (y[i] - my);
    sxx += (x[i] - mx) * (x[i] - mx);
    syy += (y[i] - my) * (y[i] - my);
  }
  return sxx * syy <= 0 ? 0 : sxy / math.sqrt(sxx * syy);
}

/// The bar's period in frames, refined between frames: the strongest
/// repetition of the onset strength between 1.2 and 6 s; 0 for none.
double _barLag(Float64List r, double fps) {
  double most = -1;
  int at = 0;
  for (int lag = (fps * 1.2).round(); lag < r.length - 1; lag++) {
    if (r[lag] > most && r[lag] >= r[lag - 1] && r[lag] >= r[lag + 1]) {
      most = r[lag];
      at = lag;
    }
  }
  if (at == 0) return 0;
  final double a = r[at - 1];
  final double b = r[at];
  final double c = r[at + 1];
  final double d = a - 2 * b + c;
  return at + (d == 0 ? 0 : (0.5 * (a - c) / d).clamp(-0.5, 0.5));
}

/// The largest power of two up to 1.5 times [x].
int _pow2Near(double x) {
  int n = 1;
  while (n * 2 <= x * 1.5) {
    n *= 2;
  }
  return n;
}

/// The onset strength: the summed rise of the log power in 24 bands from
/// 30 Hz to 8 kHz, one value per hop of about 12 ms.
final class _Onsets {
  _Onsets(int rate) : n = _pow2Near(rate * 0.0464) {
    hop = n ~/ 4;
    fps = rate / hop;
    _fft = FFT(n);
    _window = Window.hanning(n);
    _ring = Float64List(n);
    _frame = Float64List(n);
    final double lo = math.log(30);
    final double hi = math.log(math.min(8000, rate / 2 * 0.95));
    _bandOf = Int16List(n ~/ 2 + 1)..fillRange(0, n ~/ 2 + 1, -1);
    for (int k = 1; k <= n ~/ 2; k++) {
      final double hz = k * rate / n;
      if (hz < 30 || math.log(hz) >= hi) continue;
      _bandOf[k] = ((math.log(hz) - lo) / (hi - lo) * _bands).floor().clamp(
        0,
        _bands - 1,
      );
    }
  }

  static const int _bands = 24;

  final int n;
  late final int hop;
  late final double fps;
  late final FFT _fft;
  late final Float64List _window;
  late final Float64List _ring;
  late final Float64List _frame;
  late final Int16List _bandOf;
  final Float64List _power = Float64List(_bands);
  final Float64List _last = Float64List(_bands);
  int _filled = 0;
  int _since = 0;
  bool _first = true;

  /// One value per hop.
  final List<double> strength = [];

  void add(double x) {
    _ring[_filled % n] = x;
    _filled++;
    if (_filled < n) return;
    if (_filled > n && ++_since < hop) return;
    _since = 0;
    for (int i = 0; i < n; i++) {
      _frame[i] = _ring[(_filled + i) % n] * _window[i];
    }
    final Float64x2List s = _fft.realFft(_frame);
    _power.fillRange(0, _bands, 0);
    for (int k = 1; k <= n ~/ 2; k++) {
      final int b = _bandOf[k];
      if (b >= 0) _power[b] += s[k].x * s[k].x + s[k].y * s[k].y;
    }
    double rise = 0;
    for (int b = 0; b < _bands; b++) {
      final double v = math.log(1 + 1000 * math.sqrt(_power[b]) / n);
      if (!_first && v > _last[b]) rise += v - _last[b];
      _last[b] = v;
    }
    _first = false;
    strength.add(rise);
  }
}

/// The autocorrelation of [env], each window of 12 s (half overlapping)
/// detrended by a 0.5 s moving average, rectified, normalised to its lag 0
/// and averaged over the windows.
Float64List _meanAcf(List<double> env, double fps, int maxLag) {
  final int window = (fps * 12).round();
  final int half = (fps * 0.5).round() ~/ 2;
  final Float64List sum = Float64List(maxLag + 1);
  int count = 0;
  void one(int from, int to) {
    final int length = to - from;
    final Float64List prefix = Float64List(length + 1);
    for (int i = 0; i < length; i++) {
      prefix[i + 1] = prefix[i] + env[from + i];
    }
    final Float64List d = Float64List(length);
    for (int i = 0; i < length; i++) {
      final int a = math.max(0, i - half);
      final int b = math.min(length, i + half + 1);
      d[i] = math.max(0, env[from + i] - (prefix[b] - prefix[a]) / (b - a));
    }
    final Float64List r = Float64List(maxLag + 1);
    for (int lag = 0; lag <= maxLag && lag < length; lag++) {
      double s = 0;
      for (int i = lag; i < length; i++) {
        s += d[i] * d[i - lag];
      }
      r[lag] = s / (length - lag);
    }
    if (r[0] <= 0) return;
    for (int i = 0; i <= maxLag; i++) {
      sum[i] += r[i] / r[0];
    }
    count++;
  }

  if (env.length <= window) {
    one(0, env.length);
  } else {
    for (int from = 0; from + window <= env.length; from += window ~/ 2) {
      one(from, from + window);
    }
  }
  if (count > 0) {
    for (int i = 0; i <= maxLag; i++) {
      sum[i] /= count;
    }
  }
  return sum;
}

/// The largest value of [a] within 3 % of [lag].
double _peakNear(Float64List a, double lag) {
  final int lo = (lag * 0.97).floor();
  final int hi = (lag * 1.03).ceil();
  double m = 0;
  for (int i = math.max(1, lo); i <= hi && i < a.length; i++) {
    m = math.max(m, a[i]);
  }
  return m;
}

/// A chroma at a tenth of a semitone (120 bins, bin 0 on C), kept apart for
/// the bass (below 200 Hz) and the rest, from the sound decimated to about
/// 11 kHz: spectral peaks above twice their local floor, between 45 Hz and
/// 2.1 kHz, weighted by their magnitude.
final class _Chroma {
  _Chroma(int rate) {
    _decimate = math.max(1, (rate / 11025).floor());
    _rate = rate / _decimate;
    n = _pow2Near(_rate * 0.6);
    hop = n ~/ 4;
    _fft = FFT(n);
    _window = Window.hanning(n);
    _ring = Float64List(n);
    _frame = Float64List(n);
    final double cutoff = math.min(0.45 * _rate, 4500);
    _filters = [
      _Biquad.highpass(35, rate.toDouble(), 0.7071),
      // A fourth-order Butterworth low-pass against aliasing.
      _Biquad.lowpass(cutoff, rate.toDouble(), 0.5412),
      _Biquad.lowpass(cutoff, rate.toDouble(), 1.3066),
    ];
  }

  late final int _decimate;
  late final double _rate;
  late final int n;
  late final int hop;
  late final FFT _fft;
  late final Float64List _window;
  late final Float64List _ring;
  late final Float64List _frame;
  late final List<_Biquad> _filters;
  int _phase = 0;
  int _filled = 0;
  int _since = 0;

  final Float64List bass = Float64List(120);
  final Float64List treble = Float64List(120);
  double tonalnessSum = 0;
  int transforms = 0;

  void add(double x) {
    double y = x;
    for (final _Biquad f in _filters) {
      y = f.run(y);
    }
    if (++_phase < _decimate) return;
    _phase = 0;
    _ring[_filled % n] = y;
    _filled++;
    if (_filled < n) return;
    if (_filled > n && ++_since < hop) return;
    _since = 0;
    _transform();
  }

  void _transform() {
    for (int i = 0; i < n; i++) {
      _frame[i] = _ring[(_filled + i) % n] * _window[i];
    }
    final Float64x2List s = _fft.realFft(_frame);
    final int kLo = (45 * n / _rate).floor();
    final int kHi = math.min(n ~/ 2 - 1, (2100 * n / _rate).ceil());
    final Float64List mag = Float64List(kHi + 2);
    double total = 0;
    double most = 0;
    for (int k = math.max(1, kLo - 1); k <= kHi + 1; k++) {
      mag[k] = math.sqrt(s[k].x * s[k].x + s[k].y * s[k].y);
      if (k >= kLo && k <= kHi) {
        total += mag[k];
        if (mag[k] > most) most = mag[k];
      }
    }
    double peaks = 0;
    for (int k = math.max(kLo, 2); k <= kHi; k++) {
      final double a = mag[k - 1];
      final double b = mag[k];
      final double c = mag[k + 1];
      if (b <= a || b < c) continue;
      // A peak stands above its neighbours' neighbours, not a window skirt.
      if (k >= 3 &&
          k + 2 < mag.length &&
          b < 1.5 * math.min(mag[k - 2], mag[k + 2])) {
        continue;
      }
      final double d = a - 2 * b + c;
      final double off = d == 0 ? 0 : 0.5 * (a - c) / d;
      final double hz = (k + off) * _rate / n;
      if (hz < 45) continue;
      peaks += b;
      if (b < most * 0.01) continue;
      double floor = 0;
      int count = 0;
      for (int j = k - 12; j <= k + 12; j++) {
        if ((j - k).abs() <= 2 || j < 1 || j >= mag.length) continue;
        floor += mag[j];
        count++;
      }
      final double above = b - 2 * (count == 0 ? 0 : floor / count);
      if (above <= 0) continue;
      final double midi = 69 + 12 * math.log(hz / 440) / math.ln2;
      final int fine = ((midi * 10).round() % 120 + 120) % 120;
      if (hz < 200) {
        bass[fine] += above;
      } else {
        treble[fine] += above;
      }
    }
    tonalnessSum += total <= 0 ? 0 : peaks / total;
    transforms++;
  }
}

/// The tuning (an offset of -5 to 4 tenths of a semitone; found when
/// [offset] is null) and the 12 pitch classes folded from a fine chroma,
/// each fine bin weighted by its distance from the semitone.
({int offset, Float64List chroma}) _fold(Float64List fine, int? offset) {
  int tuning = offset ?? 0;
  if (offset == null) {
    double best = -1;
    for (int o = -5; o < 5; o++) {
      double s = 0;
      for (int p = 0; p < 12; p++) {
        s += fine[(p * 10 + o + 120) % 120];
      }
      if (s > best) {
        best = s;
        tuning = o;
      }
    }
  }
  final Float64List c = Float64List(12);
  for (int i = 0; i < 120; i++) {
    final int rel = ((i - tuning) % 120 + 120) % 120;
    final int pitch = ((rel + 5) ~/ 10) % 12;
    final int distance = (rel - ((rel + 5) ~/ 10) * 10).abs();
    final double w = math.cos(distance / 10 * math.pi / 2);
    c[pitch] += fine[i] * w * w;
  }
  return (offset: tuning, chroma: c);
}

/// A second-order filter section (RBJ cookbook).
final class _Biquad {
  _Biquad.lowpass(double cutoff, double rate, double q) {
    final double k = math.tan(math.pi * cutoff / rate);
    final double norm = 1 / (1 + k / q + k * k);
    b0 = k * k * norm;
    b1 = 2 * b0;
    b2 = b0;
    a1 = 2 * (k * k - 1) * norm;
    a2 = (1 - k / q + k * k) * norm;
  }

  _Biquad.highpass(double cutoff, double rate, double q) {
    final double k = math.tan(math.pi * cutoff / rate);
    final double norm = 1 / (1 + k / q + k * k);
    b0 = norm;
    b1 = -2 * norm;
    b2 = norm;
    a1 = 2 * (k * k - 1) * norm;
    a2 = (1 - k / q + k * k) * norm;
  }

  late final double b0;
  late final double b1;
  late final double b2;
  late final double a1;
  late final double a2;
  double _x1 = 0;
  double _x2 = 0;
  double _y1 = 0;
  double _y2 = 0;

  double run(double x) {
    final double y = b0 * x + b1 * _x1 + b2 * _x2 - a1 * _y1 - a2 * _y2;
    _x2 = _x1;
    _x1 = x;
    _y2 = _y1;
    _y1 = y;
    return y;
  }
}
