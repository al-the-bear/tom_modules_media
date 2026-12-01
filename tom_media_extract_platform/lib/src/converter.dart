/// Mixing and resampling decoded sound, block by block.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:tom_media_model/tom_media_model.dart';

/// A piece of converted sound: its first frame's index in the target
/// format, counted from the start of the media, and its interleaved samples.
typedef ConvertedBlock = ({int first, Float32List samples});

/// Mixes decoded sound to the channels asked for and resamples it to the
/// rate asked for, with a windowed-sinc filter.
///
/// The decoded blocks are placed by their position (their first frame's
/// index at the source rate, counted from the start of the media), not by
/// their order: a block that starts later than the one before ended leaves
/// silence, one that overlaps it has the overlap dropped. So an output frame
/// is computed at its exact time whatever the decoder's blocks are, and two
/// neighbouring ranges of one file fit without a gap or an overlap.
///
/// Mixing rule, the same on every platform: to mono the channels are
/// averaged; mono to more channels is copied; otherwise channel `c` takes
/// source channel `c % sourceChannels`.
final class PcmConverter {
  PcmConverter({
    required this.sourceRate,
    required this.sourceChannels,
    required this.target,
    this.firstFrame = 0,
    this.granule,
    this.leadIn = 0,
    this.halfWidth = 8,
  }) : _ratioUp = target.sampleRate ~/ _gcd(target.sampleRate, sourceRate),
       _ratioDown = sourceRate ~/ _gcd(target.sampleRate, sourceRate) {
    final double cutoff = target.sampleRate < sourceRate
        ? 0.95 * target.sampleRate / sourceRate
        : 1.0;
    _cutoff = cutoff;
    _width = (halfWidth / cutoff).ceil();
    _weights = List<Float32List?>.filled(_ratioUp, null);
  }

  /// Frames a second of the decoded sound.
  final int sourceRate;

  /// Channels of the decoded sound.
  final int sourceChannels;

  /// The format the sound is converted to.
  final PcmFormat target;

  /// The first output frame wanted (in [target]'s frames from the start of
  /// the media); frames before it are not computed.
  final int firstFrame;

  /// The codec's frame length in source frames (1024 for AAC), on whose
  /// grid every decoded block lies; null when unknown.
  ///
  /// WebM and Matroska keep times in whole milliseconds, and AAC's frames
  /// do not last whole milliseconds: the first block's position is up to
  /// half a millisecond off. Within a millisecond of the grid it is put on
  /// it, so that every range of a file lines up with every other.
  final int? granule;

  /// Source frames the decoded sound runs before the media starts (the
  /// codec's priming): the grid of [granule] starts there, at `-leadIn`.
  final int leadIn;

  /// Half the filter's length in zero crossings of the output's band: more
  /// is sharper and slower.
  final int halfWidth;

  /// Output frames per [_ratioDown] input frames.
  final int _ratioUp;
  final int _ratioDown;
  late final double _cutoff;

  /// Half the filter's length in input frames.
  late final int _width;

  /// The filter's weights per output phase, computed when first needed.
  late final List<Float32List?> _weights;

  /// Mixed input, [target]'s channels at the source rate.
  Float32List _input = Float32List(0);
  int _inputStart = 0;
  int _inputFrames = 0;
  bool _started = false;

  /// A first block shorter than a codec frame, mixed, until the next block
  /// places it.
  ({int position, Float32List samples})? _clipped;

  /// The next output frame to compute.
  late int _next = firstFrame;

  bool get _sameRate => sourceRate == target.sampleRate;

  static int _gcd(int a, int b) => b == 0 ? a : _gcd(b, a % b);

  /// The next output frame to be computed.
  int get nextFrame => _next;

  /// Adds a decoded block of interleaved samples whose first frame is at
  /// [position] (source frames from the start of the media), and gives the
  /// output frames that can now be computed, or null when none can yet.
  /// How far a block may lie from where the one before ended and still be
  /// taken as following it: a millisecond and a frame.
  late final int _tolerance = sourceRate ~/ 1000 + 1;

  /// [position] put on the grid of [grid] frames when it lies within the
  /// tolerance of it; null when it does not.
  int? _onGrid(int position, int grid) {
    final int off = (position + leadIn) % grid;
    if (off <= _tolerance) return position - off;
    if (grid - off <= _tolerance) return position + grid - off;
    return null;
  }

  ConvertedBlock? add(int position, Float32List samples) {
    final int frames = samples.length ~/ sourceChannels;
    if (frames == 0) return null;
    final Float32List mixed = _mix(samples, frames);
    if (!_started) {
      final int? grid = granule;
      if (grid == null || grid <= 0) {
        _started = true;
        _inputStart = position;
      } else if (frames < grid && _clipped == null) {
        // A decoder's first block after a start or a seek may be a part of
        // a packet: placed when the next block shows which part.
        _clipped = (position: position, samples: mixed);
        return null;
      } else {
        _started = true;
        final clipped = _clipped;
        _clipped = null;
        if (clipped == null) {
          // A long first block may begin with the clipped end of a packet
          // (stamped with the seek's time): its end lies on the grid.
          position =
              _onGrid(position, grid) ??
              ((_onGrid(position + frames, grid) ?? position + frames) -
                  frames);
          _inputStart = position;
        } else {
          final int length = clipped.samples.length ~/ target.channels;
          final int next = _onGrid(position, grid) ?? position;
          if ((position - (clipped.position + length)).abs() <= _tolerance) {
            // The next block follows on: the part is the packet's end
            // (GStreamer cuts what lies before the seek).
            _inputStart = next - length;
          } else {
            // A gap follows: the part is the packet's start (Media
            // Foundation's Opus decoder keeps the start of the first packet
            // and drops as much as the pre-skip from its end); the gap is
            // silence.
            _inputStart = _onGrid(clipped.position, grid) ?? clipped.position;
          }
          _append(clipped.samples);
          position = next;
        }
      }
    }
    final int end = _inputStart + _inputFrames;
    // A container that keeps times in whole milliseconds (WebM, Matroska)
    // places a block up to a millisecond off: one that close follows on.
    if ((position - end).abs() <= _tolerance) position = end;
    int skip = 0;
    if (position > end) {
      _append(Float32List((position - end) * target.channels));
    } else if (position < end) {
      skip = end - position;
      if (skip >= frames) return null;
    }
    _append(
      skip == 0
          ? mixed
          : Float32List.sublistView(mixed, skip * target.channels),
    );
    return _produce(finished: false);
  }

  /// Ends the input and gives the output frames up to its end.
  ConvertedBlock? finish() {
    final clipped = _clipped;
    if (clipped != null) {
      // Nothing followed: the clipped block where its end lies on the grid.
      _clipped = null;
      final int length = clipped.samples.length ~/ target.channels;
      final int end = clipped.position + length;
      _started = true;
      _inputStart = (_onGrid(end, granule!) ?? end) - length;
      _append(clipped.samples);
    }
    return _started ? _produce(finished: true) : null;
  }

  Float32List _mix(Float32List samples, int frames) {
    final int out = target.channels;
    final int inn = sourceChannels;
    if (out == inn) return samples;
    final Float32List mixed = Float32List(frames * out);
    if (out == 1) {
      for (int f = 0; f < frames; f++) {
        double sum = 0;
        for (int c = 0; c < inn; c++) {
          sum += samples[f * inn + c];
        }
        mixed[f] = sum / inn;
      }
    } else {
      for (int f = 0; f < frames; f++) {
        for (int c = 0; c < out; c++) {
          mixed[f * out + c] = samples[f * inn + c % inn];
        }
      }
    }
    return mixed;
  }

  void _append(Float32List mixed) {
    final int channels = target.channels;
    final int needed = (_inputFrames * channels) + mixed.length;
    if (needed > _input.length) {
      final Float32List grown = Float32List(
        math.max(needed, _input.length * 2),
      );
      grown.setRange(0, _inputFrames * channels, _input);
      _input = grown;
    }
    _input.setRange(_inputFrames * channels, needed, mixed);
    _inputFrames += mixed.length ~/ channels;
  }

  /// Drops input frames before [frame] no output needs any more.
  void _drop(int frame) {
    final int channels = target.channels;
    final int count = math.min(frame - _inputStart, _inputFrames);
    if (count <= 0) return;
    _input.setRange(
      0,
      (_inputFrames - count) * channels,
      _input,
      count * channels,
    );
    _inputStart += count;
    _inputFrames -= count;
  }

  double _sample(int frame, int channel) {
    final int at = frame - _inputStart;
    if (at < 0 || at >= _inputFrames) return 0;
    return _input[at * target.channels + channel];
  }

  ConvertedBlock? _produce({required bool finished}) {
    final int channels = target.channels;
    final int inputEnd = _inputStart + _inputFrames;
    // The last output frame that can be computed now (exclusive).
    int last;
    if (_sameRate) {
      last = inputEnd;
    } else if (finished) {
      // Every output frame whose time lies inside the input.
      last = (inputEnd * _ratioUp + _ratioDown - 1) ~/ _ratioDown;
    } else {
      // An output frame needs [_width] input frames after its centre.
      final int lastCentre = inputEnd - _width - 1;
      last = lastCentre < 0 ? 0 : (lastCentre * _ratioUp) ~/ _ratioDown + 1;
    }
    if (last <= _next) return null;
    final int first = _next;
    final Float32List out = Float32List((last - first) * channels);
    if (_sameRate) {
      for (int n = first; n < last; n++) {
        for (int c = 0; c < channels; c++) {
          out[(n - first) * channels + c] = _sample(n, c);
        }
      }
    } else {
      for (int n = first; n < last; n++) {
        final int scaled = n * _ratioDown;
        final int centre = scaled ~/ _ratioUp;
        final Float32List weights = _weightsFor(scaled % _ratioUp);
        final int from = centre - _width + 1;
        final int o = (n - first) * channels;
        final int at = from - _inputStart;
        if (at >= 0 && at + 2 * _width <= _inputFrames) {
          // The common case: every input frame is there.
          for (int c = 0; c < channels; c++) {
            double sum = 0;
            int i = at * channels + c;
            for (int k = 0; k < weights.length; k++) {
              sum += _input[i] * weights[k];
              i += channels;
            }
            out[o + c] = sum;
          }
        } else {
          for (int c = 0; c < channels; c++) {
            double sum = 0;
            for (int k = 0; k < weights.length; k++) {
              sum += _sample(from + k, c) * weights[k];
            }
            out[o + c] = sum;
          }
        }
      }
    }
    _next = last;
    final int keepFrom = _sameRate
        ? _next
        : (_next * _ratioDown) ~/ _ratioUp - _width + 1;
    _drop(keepFrom);
    return (first: first, samples: out);
  }

  /// The filter for an output frame [phase] / [_ratioUp] of an input frame
  /// after its centre: a sinc at the cutoff, shaped by a Blackman window,
  /// summing to 1 so that a constant stays constant.
  Float32List _weightsFor(int phase) {
    final Float32List? known = _weights[phase];
    if (known != null) return known;
    final double fraction = phase / _ratioUp;
    final Float32List weights = Float32List(2 * _width);
    double total = 0;
    for (int k = 0; k < weights.length; k++) {
      // The distance of input frame (centre - width + 1 + k) from the
      // output's time, in input frames.
      final double t = (k - _width + 1) - fraction;
      final double x = _cutoff * t;
      final double sinc = x == 0 ? 1 : math.sin(math.pi * x) / (math.pi * x);
      final double w = (t + _width) / (2 * _width);
      final double window = w <= 0 || w >= 1
          ? 0
          : 0.42 -
                0.5 * math.cos(2 * math.pi * w) +
                0.08 * math.cos(4 * math.pi * w);
      final double value = _cutoff * sinc * window;
      weights[k] = value;
      total += value;
    }
    if (total != 0) {
      for (int k = 0; k < weights.length; k++) {
        weights[k] /= total;
      }
    }
    return _weights[phase] = weights;
  }
}
