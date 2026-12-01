/// Evening the level of speech before the voice activity detector sees it.
library;

import 'dart:math' as math;
import 'dart:typed_data';

/// Raises quiet speech to within [band] of [target], so the detector finds
/// a quiet speaker as it finds a loud one: sentences of one recording can
/// differ by more than 20 dB, and Silero VAD then misses the quiet ones.
///
/// The level is followed over a quarter second: it rises in about 0.2 s and
/// falls in about 0.4 s, so a quiet sentence after a loud one is raised
/// within its first second. Only speech is measured: sound below [floor],
/// and sound not [speechAboveNoise] above the noise between words, leave
/// the gain as it is, so silence and the noise of a pause are not raised
/// towards the speech. The gain is limited to [maxGain] and changes
/// smoothly from sample to sample.
/// Only what the detector sees is evened; the recognizer gets the sound as
/// it was.
final class LevelEvener {
  LevelEvener({
    this.target = -20,
    this.floor = -60,
    this.maxGain = 30,
    this.maxCut = 0,
    this.speechAboveNoise = 6,
    this.band = 12,
    int sampleRate = 16000,
  }) : _window = sampleRate ~/ 31;

  /// The level speech is brought to, in dBFS.
  final double target;

  /// The level below which sound is silence and left as it is, in dBFS.
  final double floor;

  /// The most speech is raised, in dB.
  final double maxGain;

  /// The most loud speech is lowered, in dB. None by default: the detector
  /// finds loud speech, and every change of gain moves where it says a
  /// stretch starts and ends.
  final double maxCut;

  /// How far from [target] speech may be and be left as it is, in dB.
  final double band;

  /// How far above the noise between words sound must be to count as
  /// speech, in dB. The noise is the quietest 32 ms of the last two
  /// seconds.
  final double speechAboveNoise;

  /// About 32 ms: the level is measured per window.
  final int _window;

  final List<double> _recent = [];
  final List<double> _windows = [];
  double? _level;
  double _gain = 1;
  int _filled = 0;
  double _sum = 0;

  /// The gain at the start and at the end of the window under way: set when
  /// the window starts, so a stream gives the same samples however it is
  /// cut into chunks.
  double _from = 1;
  double _to = 1;

  /// [samples] evened, as a new list.
  Float32List process(Float32List samples) {
    final Float32List out = Float32List(samples.length);
    for (int i = 0; i < samples.length; i++) {
      if (_filled == 0) {
        _from = _to;
        _to = _gain;
      }
      final double s = samples[i];
      _sum += s * s;
      _filled++;
      final double g = _from + (_to - _from) * _filled / _window;
      out[i] = (s * g).clamp(-1.0, 1.0);
      if (_filled == _window) {
        _measure(_sum / _window);
        _filled = 0;
        _sum = 0;
      }
    }
    return out;
  }

  void _measure(double meanSquare) {
    double db(double ms) => 10 * math.log(math.max(ms, 1e-12)) / math.ln10;
    // The noise between words: the quietest window of the last two seconds.
    _windows.add(db(meanSquare));
    if (_windows.length > 62) _windows.removeAt(0);
    final double noise = _windows.reduce(math.min);
    _recent.add(meanSquare);
    if (_recent.length > 8) _recent.removeAt(0);
    final double short = db(
      _recent.fold(0.0, (double a, double b) => a + b) / _recent.length,
    );
    // Only speech moves the level: sound above the floor and clearly above
    // the noise. A pause in noisy sound leaves the gain as it was, so the
    // noise is not raised towards the speech.
    if (short < floor || short < noise + speechAboveNoise) return;
    final double? level = _level;
    if (level == null) {
      _level = short;
    } else {
      // Per window of 32 ms: about 0.2 s to rise, about 0.4 s to fall.
      final double rate = short > level ? 0.15 : 0.08;
      _level = level + (short - level) * rate;
    }
    // Within [band] of the target the sound is left as it is: the detector
    // takes speech at any comfortable level, and every change of gain moves
    // where it says a stretch starts and ends. Beyond it, speech is brought
    // to the band's edge.
    final double off = target - _level!;
    final double gainDb =
        (off > band
                ? off - band
                : off < -band
                ? off + band
                : 0.0)
            .clamp(-maxCut, maxGain);
    _gain = math.pow(10, gainDb / 20).toDouble();
  }
}
