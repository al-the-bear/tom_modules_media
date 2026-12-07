/// The true peak after ITU-R BS.1770-4 Annex 2.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:tom_media_model/tom_media_model.dart';

/// The true peak of a sound: the largest value of its waveform between the
/// samples, found by oversampling each channel four times with the 48-tap
/// polyphase interpolation filter of ITU-R BS.1770-4 Annex 2, streamed.
///
/// Below 96 kHz the signal is oversampled four times, below 192 kHz twice
/// (the filter's even phases), above that not at all, as the standard
/// recommends. The sample peak counts too, so the true peak is never below
/// it.
final class TruePeakMeter {
  TruePeakMeter(this.format)
    : _history = [for (int c = 0; c < format.channels; c++) Float64List(_taps)],
      _phases = format.sampleRate < 96000
          ? const [0, 1, 2, 3]
          : format.sampleRate < 192000
          ? const [0, 2]
          : const [0];

  final PcmFormat format;
  final List<Float64List> _history;
  final List<int> _phases;
  int _at = 0;
  double _peak = 0;

  static const int _taps = 12;

  /// The filter of BS.1770-4 Annex 2, one row of 12 taps per phase.
  static const List<List<double>> _filter = [
    [
      0.0017089843750, 0.0109863281250, -0.0196533203125, 0.0332031250000, //
      -0.0594482421875, 0.1373291015625, 0.9721679687500, -0.1022949218750,
      0.0476074218750, -0.0266113281250, 0.0148925781250, -0.0083007812500,
    ],
    [
      -0.0291748046875,
      0.0292968750000,
      -0.0517578125000,
      0.0891113281250,
      -0.1665039062500,
      0.4650878906250,
      0.7797851562500,
      -0.2003173828125,
      0.1015625000000,
      -0.0582275390625,
      0.0330810546875,
      -0.0189208984375,
    ],
    [
      -0.0189208984375,
      0.0330810546875,
      -0.0582275390625,
      0.1015625000000,
      -0.2003173828125,
      0.7797851562500,
      0.4650878906250,
      -0.1665039062500,
      0.0891113281250,
      -0.0517578125000,
      0.0292968750000,
      -0.0291748046875,
    ],
    [
      -0.0083007812500,
      0.0148925781250,
      -0.0266113281250,
      0.0476074218750,
      -0.1022949218750,
      0.9721679687500,
      0.1373291015625,
      -0.0594482421875,
      0.0332031250000,
      -0.0196533203125,
      0.0109863281250,
      0.0017089843750,
    ],
  ];

  /// Adds interleaved [samples] of [format].
  void add(Float32List samples) {
    final int channels = format.channels;
    for (int at = 0; at < samples.length; at += channels) {
      // The ring holds the last 12 samples; [_at] is where the newest goes.
      for (int c = 0; c < channels; c++) {
        final double x = samples[at + c];
        final Float64List h = _history[c];
        h[_at] = x;
        if (x.abs() > _peak) _peak = x.abs();
        for (final int p in _phases) {
          final List<double> taps = _filter[p];
          double y = 0;
          // taps[k] weighs the sample k steps back.
          for (int k = 0; k < _taps; k++) {
            y += taps[k] * h[(_at - k + _taps) % _taps];
          }
          if (y.abs() > _peak) _peak = y.abs();
        }
      }
      _at = (_at + 1) % _taps;
    }
  }

  /// The true peak as an amplitude (1 is full scale).
  double get peak => _peak;

  /// The true peak in dBTP; -160 for silence.
  double get dbtp => _peak <= 0 ? -160 : 20 * math.log(_peak) / math.ln10;
}
