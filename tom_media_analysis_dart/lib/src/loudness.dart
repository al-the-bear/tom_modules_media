/// EBU R128 loudness after ITU-R BS.1770-4, measured per channel.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:tom_media_model/tom_media_model.dart';

/// Loudness after EBU R128 (ITU-R BS.1770-4, EBU Tech 3341 and 3342),
/// streamed.
///
/// Each channel is K-weighted on its own (two biquads whose coefficients
/// are computed for the sample rate, as libebur128 does), and the mean
/// squares of the channels are summed with their weights per 100 ms
/// sub-block, before any mix-down: a stereo recording measures what the
/// standard says, not what its mono mix would. From the sub-blocks come
/// the momentary blocks (400 ms every 100 ms) with the absolute (-70 LUFS)
/// and relative (-10 LU) gates of the integrated loudness, the short-term
/// loudness (3 s every 100 ms) and the loudness range (the 10th to the
/// 95th percentile of the short-term values passing -70 LUFS and a gate
/// 20 LU below their mean).
///
/// Memory grows by one number per 100 ms of sound (300 kB for 24 hours);
/// samples are never kept.
final class EbuR128Meter {
  /// A meter for sound in [format]. Channel weights follow BS.1770: 1 for
  /// every channel of mono and stereo; for six channels (5.1 as L, R, C,
  /// LFE, Ls, Rs) the LFE is left out and the surrounds weigh 1.41.
  EbuR128Meter(this.format)
    : _weights = weightsFor(format.channels),
      _filters = [
        for (int c = 0; c < format.channels; c++)
          _KWeighting(format.sampleRate),
      ],
      _channelEnergy = Float64List(format.channels),
      _subBlock = (format.sampleRate / 10).round();

  /// The channel weights of BS.1770 for [channels] channels.
  static List<double> weightsFor(int channels) => channels == 6
      ? const [1, 1, 1, 0, 1.41, 1.41]
      : List<double>.filled(channels, 1);

  /// The loudness of a mean square, in LUFS; [floorDb] for silence.
  static double lufsOf(double meanSquare) => meanSquare <= 0
      ? floorDb
      : -0.691 + 10 * math.log(meanSquare) / math.ln10;

  /// What a silent block reads, in LUFS (and a silent signal in dBFS):
  /// a number, so that a result stays JSON.
  static const double floorDb = -160;

  final PcmFormat format;
  final List<double> _weights;
  final List<_KWeighting> _filters;
  final Float64List _channelEnergy;
  final int _subBlock;
  int _inSub = 0;

  /// The weighted mean square of each complete 100 ms sub-block.
  final _GrowingDoubles _subs = _GrowingDoubles();

  /// Adds interleaved [samples] of [format] (a whole number of frames).
  void add(Float32List samples) {
    final int channels = format.channels;
    if (samples.length % channels != 0) {
      throw ArgumentError.value(
        samples.length,
        'samples',
        'not a whole number of $channels-channel frames',
      );
    }
    for (int at = 0; at < samples.length; at += channels) {
      for (int c = 0; c < channels; c++) {
        final double y = _filters[c].filter(samples[at + c]);
        _channelEnergy[c] += y * y;
      }
      if (++_inSub == _subBlock) {
        double sum = 0;
        for (int c = 0; c < channels; c++) {
          sum += _weights[c] * _channelEnergy[c];
          _channelEnergy[c] = 0;
        }
        _subs.add(sum / _subBlock);
        _inSub = 0;
      }
    }
  }

  /// The mean squares of every window of [subBlocks] consecutive
  /// sub-blocks, one every sub-block.
  Float64List _windows(int subBlocks) {
    final int count = _subs.length - subBlocks + 1;
    if (count <= 0) return Float64List(0);
    final Float64List out = Float64List(count);
    double sum = 0;
    for (int i = 0; i < _subs.length; i++) {
      sum += _subs[i];
      if (i >= subBlocks) sum -= _subs[i - subBlocks];
      if (i >= subBlocks - 1) out[i - subBlocks + 1] = sum / subBlocks;
    }
    return out;
  }

  /// Integrated loudness in LUFS; null when nothing passes the gates.
  double? get integrated {
    final List<double> blocks = [
      for (final double ms in _windows(4))
        if (lufsOf(ms) > -70) ms,
    ];
    if (blocks.isEmpty) return null;
    final double relative = lufsOf(_mean(blocks)) - 10;
    final List<double> gated = [
      for (final double ms in blocks)
        if (lufsOf(ms) > relative) ms,
    ];
    return lufsOf(_mean(gated));
  }

  /// The largest short-term (3 s) loudness in LUFS; null for sound shorter
  /// than 3 s.
  double? get shortTermMax {
    final Float64List windows = _windows(30);
    if (windows.isEmpty) return null;
    return lufsOf(windows.reduce(math.max));
  }

  /// The loudness range in LU; null when no short-term value passes the
  /// gates.
  double? get range {
    final List<double> shorts = [
      for (final double ms in _windows(30))
        if (lufsOf(ms) > -70) ms,
    ];
    if (shorts.isEmpty) return null;
    final double relative = lufsOf(_mean(shorts)) - 20;
    final List<double> gated = [
      for (final double ms in shorts)
        if (lufsOf(ms) > relative) lufsOf(ms),
    ]..sort();
    double at(double p) => gated[((gated.length - 1) * p).round()];
    return at(0.95) - at(0.10);
  }

  /// The three figures as the model holds them.
  Loudness get loudness => Loudness(
    integrated: integrated,
    shortTermMax: shortTermMax,
    range: range,
  );

  static double _mean(List<double> values) =>
      values.fold<double>(0, (double a, double b) => a + b) / values.length;
}

/// The K-weighting of BS.1770 for one channel: a high shelf (the head)
/// and a high pass (RLB), with libebur128's analogue-prototype parameters
/// so that the response is the standard's at any sample rate.
final class _KWeighting {
  _KWeighting(int rate) {
    double f0 = 1681.974450955533;
    const double g = 3.999843853973347;
    double q = 0.7071752369554196;
    double k = math.tan(math.pi * f0 / rate);
    final double vh = math.pow(10, g / 20).toDouble();
    final double vb = math.pow(vh, 0.4996667741545416).toDouble();
    double a0 = 1 + k / q + k * k;
    _b10 = (vh + vb * k / q + k * k) / a0;
    _b11 = 2 * (k * k - vh) / a0;
    _b12 = (vh - vb * k / q + k * k) / a0;
    _a11 = 2 * (k * k - 1) / a0;
    _a12 = (1 - k / q + k * k) / a0;
    f0 = 38.13547087602444;
    q = 0.5003270373238773;
    k = math.tan(math.pi * f0 / rate);
    a0 = 1 + k / q + k * k;
    _a21 = 2 * (k * k - 1) / a0;
    _a22 = (1 - k / q + k * k) / a0;
  }

  late final double _b10, _b11, _b12, _a11, _a12, _a21, _a22;
  double _x1 = 0, _x2 = 0, _y1 = 0, _y2 = 0;
  double _u1 = 0, _u2 = 0, _z1 = 0, _z2 = 0;

  double filter(double x) {
    final double y =
        _b10 * x + _b11 * _x1 + _b12 * _x2 - _a11 * _y1 - _a12 * _y2;
    _x2 = _x1;
    _x1 = x;
    _y2 = _y1;
    _y1 = y;
    final double z = y - 2 * _u1 + _u2 - _a21 * _z1 - _a22 * _z2;
    _u2 = _u1;
    _u1 = y;
    _z2 = _z1;
    _z1 = z;
    return z;
  }
}

/// A list of doubles that grows in blocks, without copying what it holds.
final class _GrowingDoubles {
  static const int _block = 4096;
  final List<Float64List> _blocks = [];
  int length = 0;

  void add(double value) {
    if (length % _block == 0) _blocks.add(Float64List(_block));
    _blocks[length ~/ _block][length % _block] = value;
    length++;
  }

  double operator [](int i) => _blocks[i ~/ _block][i % _block];
}
