/// The streaming signal analyzer.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:fftea/fftea.dart';
import 'package:tom_media_analysis/tom_media_analysis.dart';

import 'loudness.dart';
import 'true_peak.dart';

/// The signal figures of a sound fed chunk by chunk ([MediaSignalAnalyzer]):
/// peak and RMS, the EBU R128 loudness measured per channel
/// ([EbuR128Meter]), the true peak ([TruePeakMeter]), a waveform and a
/// spectrogram. It never holds the sound: an hour costs what a minute
/// costs, apart from one number per 100 ms for the loudness.
///
/// The format is the first chunk's; every chunk after it must have the
/// same. Any sample rate and channel count is measured as it is: there is
/// no reason to resample for the loudness, which is defined at every rate.
///
/// **Sized for display whatever the length.** The waveform holds between
/// [waveformBuckets] and twice as many buckets (a minimum and a maximum
/// over all channels each), the spectrogram between [spectrogramColumns]
/// and twice as many columns: when they reach twice the number asked for,
/// neighbours are merged in pairs and each bucket covers twice the time.
/// With [expected] the bucket length is chosen up front, so a sound of the
/// length expected is not merged at all; a shorter sound has fewer
/// buckets, never empty ones.
///
/// The spectrogram is of the channels' mean: a 2048-point FFT with a Hann
/// window every 512 samples, its power averaged into [spectrogramBands]
/// bands spaced evenly on a logarithmic scale from 50 Hz to half the
/// sample rate, in dB where a full-scale sine filling a band reads 0.
final class DartSignalAnalyzer implements MediaSignalAnalyzer {
  DartSignalAnalyzer({
    this.expected,
    this.waveformBuckets = 1000,
    this.spectrogramColumns = 600,
    this.spectrogramBands = 64,
    this.truePeak = true,
  }) : assert(waveformBuckets >= 0),
       assert(spectrogramColumns >= 0),
       assert(spectrogramBands > 0);

  /// The sound's length when known, to size the buckets.
  final Duration? expected;

  /// The waveform's number of buckets; 0 for none.
  final int waveformBuckets;

  /// The spectrogram's number of columns; 0 for none.
  final int spectrogramColumns;

  /// The spectrogram's frequency bands.
  final int spectrogramBands;

  /// Whether to find the true peak (four multiplications per sample and
  /// channel for each of four phases); false leaves it null.
  final bool truePeak;

  /// The lowest band's lower edge, in Hz.
  static const double lowestHz = 50;

  static const int _fftSize = 2048;
  static const int _hop = 512;

  PcmFormat? _format;
  EbuR128Meter? _loudness;
  TruePeakMeter? _truePeak;
  _Buckets? _wave;
  _Spectrum? _spectrum;
  int _frames = 0;
  double _peak = 0;
  double _energy = 0;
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
    _loudness!.add(samples);
    _truePeak?.add(samples);
    final _Buckets? wave = _wave;
    final _Spectrum? spectrum = _spectrum;
    for (int at = 0; at < samples.length; at += channels) {
      double low = double.infinity;
      double high = double.negativeInfinity;
      double sum = 0;
      for (int c = 0; c < channels; c++) {
        final double x = samples[at + c];
        if (!x.isFinite) {
          // One NaN would turn every figure into NaN, which is no number
          // to show and no JSON to store.
          throw ArgumentError.value(
            x,
            'chunk.samples',
            'sample ${at ~/ channels} of the chunk at ${chunk.start} '
                'is not a number',
          );
        }
        if (x.abs() > _peak) _peak = x.abs();
        _energy += x * x;
        if (x < low) low = x;
        if (x > high) high = x;
        sum += x;
      }
      wave?.add(low, high);
      spectrum?.add(sum / channels);
    }
    _frames += samples.length ~/ channels;
  }

  PcmFormat _start(PcmFormat format) {
    _loudness = EbuR128Meter(format);
    if (truePeak) _truePeak = TruePeakMeter(format);
    final int? expectedFrames = expected == null
        ? null
        : expected!.inMicroseconds * format.sampleRate ~/ 1000000;
    if (waveformBuckets > 0) {
      _wave = _Buckets(
        waveformBuckets,
        _perBucket(expectedFrames, waveformBuckets),
      );
    }
    if (spectrogramColumns > 0) {
      _spectrum = _Spectrum(
        format.sampleRate,
        spectrogramColumns,
        _perBucket(
          expectedFrames == null ? null : expectedFrames ~/ _hop,
          spectrogramColumns,
        ),
        spectrogramBands,
      );
    }
    return format;
  }

  static int _perBucket(int? expected, int buckets) =>
      expected == null ? 1 : math.max(1, (expected / buckets).ceil());

  @override
  AudioAnalysis finish() {
    if (_finished) throw StateError('finish called twice');
    _finished = true;
    final PcmFormat? format = _format;
    if (format == null) {
      return const AudioAnalysis(
        duration: Duration.zero,
        peakDbfs: EbuR128Meter.floorDb,
        rmsDbfs: EbuR128Meter.floorDb,
        loudness: Loudness(),
      );
    }
    final Duration duration = Duration(
      microseconds: _frames * 1000000 ~/ format.sampleRate,
    );
    final double meanSquare = _energy / (_frames * format.channels);
    return AudioAnalysis(
      duration: duration,
      peakDbfs: _db(_peak),
      rmsDbfs: meanSquare <= 0
          ? EbuR128Meter.floorDb
          : 10 * math.log(meanSquare) / math.ln10,
      loudness: _loudness!.loudness,
      truePeakDbtp: _truePeak?.dbtp,
      waveform: _wave?.result(duration),
      spectrogram: _spectrum?.result(duration),
    );
  }

  static double _db(double amplitude) => amplitude <= 0
      ? EbuR128Meter.floorDb
      : 20 * math.log(amplitude) / math.ln10;

  @override
  Future<void> dispose() async {}
}

/// Minimum and maximum per bucket, merged in pairs at twice the target.
final class _Buckets {
  _Buckets(this._target, this._perBucket);

  final int _target;
  int _perBucket;
  final List<double> _min = [];
  final List<double> _max = [];
  int _inBucket = 0;
  double _low = double.infinity;
  double _high = double.negativeInfinity;

  void add(double low, double high) {
    if (low < _low) _low = low;
    if (high > _high) _high = high;
    if (++_inBucket < _perBucket) return;
    _close();
  }

  void _close() {
    _min.add(_low);
    _max.add(_high);
    _inBucket = 0;
    _low = double.infinity;
    _high = double.negativeInfinity;
    if (_min.length >= 2 * _target) {
      _halve(_min, math.min);
      _halve(_max, math.max);
      _perBucket *= 2;
    }
  }

  static void _halve(List<double> values, double Function(double, double) f) {
    final int half = values.length ~/ 2;
    for (int i = 0; i < half; i++) {
      values[i] = f(values[2 * i], values[2 * i + 1]);
    }
    values.length = half;
  }

  Waveform result(Duration duration) {
    if (_inBucket > 0) {
      _min.add(_low);
      _max.add(_high);
    }
    return Waveform(
      min: Float32List.fromList(_min),
      max: Float32List.fromList(_max),
      duration: duration,
    );
  }
}

/// The spectrogram: FFT frames averaged into columns, merged at twice the
/// target.
final class _Spectrum {
  _Spectrum(this._rate, this._target, this._perColumn, int bands)
    : _bands = bands,
      _maxHz = _rate / 2,
      _bandOf = Int32List(DartSignalAnalyzer._fftSize ~/ 2 + 1),
      _binsPerBand = Int32List(bands),
      _frame = Float64List(DartSignalAnalyzer._fftSize),
      _ring = Float64List(DartSignalAnalyzer._fftSize),
      _sum = Float64List(bands) {
    // Each FFT bin falls into the band its centre frequency lies in;
    // bins below 50 Hz fall into none (-1). A band narrower than one bin
    // takes the bin nearest its centre, so no band is ever empty.
    const int n = DartSignalAnalyzer._fftSize;
    final double lnLow = math.log(DartSignalAnalyzer.lowestHz);
    final double lnHigh = math.log(_maxHz);
    for (int k = 0; k <= n ~/ 2; k++) {
      final double hz = k * _rate / n;
      if (hz < DartSignalAnalyzer.lowestHz) {
        _bandOf[k] = -1;
        continue;
      }
      final int band = ((math.log(hz) - lnLow) / (lnHigh - lnLow) * bands)
          .floor()
          .clamp(0, bands - 1);
      _bandOf[k] = band;
      _binsPerBand[band]++;
    }
    _nearest = Int32List(bands);
    for (int b = 0; b < bands; b++) {
      final double centre = math.exp(
        lnLow + (b + 0.5) / bands * (lnHigh - lnLow),
      );
      _nearest[b] = (centre * n / _rate).round().clamp(0, n ~/ 2);
    }
  }

  final int _rate;
  final int _target;
  int _perColumn;
  final int _bands;
  final double _maxHz;
  final Int32List _bandOf;
  final Int32List _binsPerBand;
  late final Int32List _nearest;
  final Float64List _frame;
  final Float64List _ring;
  final Float64List _sum;
  final FFT _fft = FFT(DartSignalAnalyzer._fftSize);
  final Float64List _window = Window.hanning(DartSignalAnalyzer._fftSize);
  int _filled = 0;
  int _sinceHop = 0;
  int _inColumn = 0;
  final List<Float64List> _columns = [];

  void add(double x) {
    const int n = DartSignalAnalyzer._fftSize;
    _ring[_filled % n] = x;
    _filled++;
    if (_filled < n) return;
    if (_filled > n && ++_sinceHop < DartSignalAnalyzer._hop) return;
    _sinceHop = 0;
    _transform();
  }

  void _transform() {
    const int n = DartSignalAnalyzer._fftSize;
    for (int i = 0; i < n; i++) {
      _frame[i] = _ring[(_filled + i) % n] * _window[i];
    }
    final Float64x2List spectrum = _fft.realFft(_frame);
    final Float64List power = Float64List(_bands);
    for (int k = 0; k <= n ~/ 2; k++) {
      final int band = _bandOf[k];
      if (band < 0 || _binsPerBand[band] == 0) continue;
      final Float64x2 z = spectrum[k];
      power[band] += z.x * z.x + z.y * z.y;
    }
    for (int b = 0; b < _bands; b++) {
      if (_binsPerBand[b] == 0) {
        final Float64x2 z = spectrum[_nearest[b]];
        _sum[b] += z.x * z.x + z.y * z.y;
      } else {
        _sum[b] += power[b] / _binsPerBand[b];
      }
    }
    if (++_inColumn == _perColumn) _close();
  }

  void _close() {
    final Float64List column = Float64List(_bands);
    for (int b = 0; b < _bands; b++) {
      column[b] = _sum[b] / _inColumn;
      _sum[b] = 0;
    }
    _columns.add(column);
    _inColumn = 0;
    if (_columns.length >= 2 * _target) {
      final int half = _columns.length ~/ 2;
      for (int i = 0; i < half; i++) {
        final Float64List a = _columns[2 * i];
        final Float64List b = _columns[2 * i + 1];
        for (int j = 0; j < _bands; j++) {
          a[j] = (a[j] + b[j]) / 2;
        }
        _columns[i] = a;
      }
      _columns.length = half;
      _perColumn *= 2;
    }
  }

  Spectrogram result(Duration duration) {
    // A sound shorter than one FFT frame still gets its one column.
    if (_filled > 0 && _filled < DartSignalAnalyzer._fftSize) {
      _filled += DartSignalAnalyzer._fftSize - _filled;
      _transform();
    }
    if (_inColumn > 0) _close();
    // |X|^2 of a full-scale sine under a Hann window is (n/4)^2.
    const double fullScale =
        (DartSignalAnalyzer._fftSize / 4) * (DartSignalAnalyzer._fftSize / 4);
    return Spectrogram(
      columns: [
        for (final Float64List column in _columns)
          Float32List.fromList([
            for (final double p in column)
              p <= 0
                  ? EbuR128Meter.floorDb
                  : math.max(
                      EbuR128Meter.floorDb,
                      10 * math.log(p / fullScale) / math.ln10,
                    ),
          ]),
      ],
      bands: _bands,
      minHz: DartSignalAnalyzer.lowestHz,
      maxHz: _maxHz,
      duration: duration,
    );
  }
}
