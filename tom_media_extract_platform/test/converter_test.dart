/// Mixing and resampling, placed by position.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_media_extract_platform/tom_media_extract_platform.dart';

/// [frames] frames of a sine of [frequency] at [rate], amplitude [amplitude]
/// in every one of [channels] channels, starting at frame [from].
Float32List tone({
  required int rate,
  required int frames,
  int channels = 2,
  int from = 0,
  double frequency = 440,
  double amplitude = 0.5,
}) {
  final Float32List out = Float32List(frames * channels);
  for (int f = 0; f < frames; f++) {
    final double v =
        amplitude * math.sin(2 * math.pi * frequency * (from + f) / rate);
    for (int c = 0; c < channels; c++) {
      out[f * channels + c] = v;
    }
  }
  return out;
}

/// Frequency by zero crossings, and the level in dBFS, of mono [samples].
({double frequency, double rmsDbfs}) describe(Float32List samples, int rate) {
  int crossings = 0;
  double sum = 0;
  for (int i = 0; i < samples.length; i++) {
    sum += samples[i] * samples[i];
    if (i > 0 && (samples[i - 1] < 0) != (samples[i] < 0)) crossings++;
  }
  final double seconds = samples.length / rate;
  return (
    frequency: crossings / 2 / seconds,
    rmsDbfs: 10 * math.log(sum / samples.length) / math.ln10,
  );
}

Float32List collect(List<ConvertedBlock?> blocks) {
  final List<double> out = [];
  for (final ConvertedBlock? b in blocks) {
    if (b != null) out.addAll(b.samples);
  }
  return Float32List.fromList(out);
}

void main() {
  test('44.1 kHz stereo to 16 kHz mono keeps the tone and its level', () {
    final PcmConverter converter = PcmConverter(
      sourceRate: 44100,
      sourceChannels: 2,
      target: PcmFormat.speech,
    );
    final Float32List out = collect([
      converter.add(0, tone(rate: 44100, frames: 44100 * 2)),
      converter.finish(),
    ]);
    expect(out.length, closeTo(32000, 1));
    // Leave out the edges, where the filter reaches past the sound.
    final description = describe(
      Float32List.sublistView(out, 800, 31200),
      16000,
    );
    expect(description.frequency, closeTo(440, 1));
    // A sine of 0.5 is 0.354 RMS: -9.03 dBFS.
    expect(description.rmsDbfs, closeTo(-9.03, 0.1));
  });

  test('the output does not depend on how the input was cut', () {
    final Float32List input = tone(rate: 48000, frames: 48000, channels: 1);
    Float32List run(List<int> cuts) {
      final PcmConverter converter = PcmConverter(
        sourceRate: 48000,
        sourceChannels: 1,
        target: const PcmFormat(sampleRate: 22050),
      );
      final List<ConvertedBlock?> blocks = [];
      int at = 0;
      for (final int cut in [...cuts, input.length]) {
        blocks.add(converter.add(at, Float32List.sublistView(input, at, cut)));
        at = cut;
      }
      blocks.add(converter.finish());
      return collect(blocks);
    }

    final Float32List whole = run([]);
    final Float32List cut = run([1, 1000, 1001, 7777, 30000]);
    expect(cut.length, whole.length);
    for (int i = 0; i < whole.length; i++) {
      expect(cut[i], closeTo(whole[i], 1e-6));
    }
  });

  test('a range starts at its frame, and two neighbours make the whole', () {
    final Float32List input = tone(rate: 44100, frames: 44100 * 3);
    Float32List range(int first, int? last) {
      final PcmConverter converter = PcmConverter(
        sourceRate: 44100,
        sourceChannels: 2,
        target: PcmFormat.speech,
        firstFrame: first,
      );
      final List<double> out = [];
      void take(ConvertedBlock? b) {
        if (b == null) return;
        expect(b.first, out.length + first);
        out.addAll(b.samples);
      }

      // The platform decodes from a packet before the start.
      final int from = (first * 44100 ~/ 16000) - 1500;
      take(converter.add(from, Float32List.sublistView(input, from * 2)));
      take(converter.finish());
      return Float32List.fromList(
        last == null ? out : out.sublist(0, last - first),
      );
    }

    final Float32List whole = range(8000, 40000);
    final Float32List a = range(8000, 20000);
    final Float32List b = range(20000, 40000);
    expect(whole.length, 32000);
    expect([...a, ...b].length, whole.length);
    for (int i = 0; i < whole.length; i++) {
      expect(i < a.length ? a[i] : b[i - a.length], closeTo(whole[i], 1e-6));
    }
  });

  test('a gap between blocks is silence, an overlap is dropped', () {
    final PcmConverter converter = PcmConverter(
      sourceRate: 8000,
      sourceChannels: 1,
      target: const PcmFormat(sampleRate: 8000),
    );
    final Float32List ones = Float32List(100)..fillRange(0, 100, 1);
    final Float32List out = collect([
      converter.add(0, ones),
      converter.add(150, ones),
      converter.add(200, Float32List(100)..fillRange(0, 100, 0.5)),
      // Within a millisecond (8 frames) of the end: it follows on.
      converter.add(305, Float32List(10)..fillRange(0, 10, 0.25)),
      converter.finish(),
    ]);
    expect(out.length, 310);
    expect(out.sublist(95, 105), [1, 1, 1, 1, 1, 0, 0, 0, 0, 0]);
    expect(out.sublist(148, 152), [0, 0, 1, 1]);
    // Frames 200 to 249 came twice: the first wins.
    expect(out[220], 1);
    expect(out[260], 0.5);
    expect(out.sublist(298, 302), [0.5, 0.5, 0.25, 0.25]);
  });

  test('mono becomes stereo by copying, stereo mono by averaging', () {
    final PcmConverter up = PcmConverter(
      sourceRate: 16000,
      sourceChannels: 1,
      target: const PcmFormat(sampleRate: 16000, channels: 2),
    );
    expect(up.add(0, Float32List.fromList([0.25, -0.5]))!.samples, [
      0.25,
      0.25,
      -0.5,
      -0.5,
    ]);
    final PcmConverter down = PcmConverter(
      sourceRate: 16000,
      sourceChannels: 2,
      target: PcmFormat.speech,
    );
    expect(down.add(0, Float32List.fromList([1, 0, 0.5, -0.5]))!.samples, [
      0.5,
      0,
    ]);
  });

  test('upsampling keeps the tone', () {
    final PcmConverter converter = PcmConverter(
      sourceRate: 16000,
      sourceChannels: 1,
      target: const PcmFormat(sampleRate: 48000),
    );
    final Float32List out = collect([
      converter.add(0, tone(rate: 16000, frames: 16000, channels: 1)),
      converter.finish(),
    ]);
    expect(out.length, 48000);
    final d = describe(Float32List.sublistView(out, 2400, 45600), 48000);
    expect(d.frequency, closeTo(440, 1));
    expect(d.rmsDbfs, closeTo(-9.03, 0.1));
  });

  test('a first block a little off the codec\'s grid is put on it', () {
    Float32List range(int position) {
      final PcmConverter converter = PcmConverter(
        sourceRate: 44100,
        sourceChannels: 1,
        target: const PcmFormat(sampleRate: 44100),
        firstFrame: 2048,
        granule: 1024,
      );
      // The block truly starts at 1024; the container says up to 22 frames
      // off, as a millisecond rounding does.
      final Float32List input = tone(
        rate: 44100,
        frames: 4096,
        channels: 1,
        from: 1024,
      );
      return converter.add(position, input)!.samples;
    }

    final Float32List exact = range(1024);
    for (final int off in [-22, -1, 13, 22]) {
      expect(range(1024 + off), exact, reason: 'off by $off');
    }
  });

  test('a clipped first block the next follows on ends where the next '
      'starts, on the grid after the lead-in', () {
    // Opus: 960-frame packets whose grid starts 312 frames (the pre-skip)
    // before the media. A decoder's first block after a seek is the last
    // 696 frames of a packet, stamped with the seek's time (GStreamer); the
    // next block follows on, up to a millisecond off.
    Float32List range(int clippedStamp, int nextStamp) {
      final PcmConverter converter = PcmConverter(
        sourceRate: 48000,
        sourceChannels: 1,
        target: const PcmFormat(sampleRate: 48000),
        firstFrame: 62500,
        granule: 960,
        leadIn: 312,
      );
      // The clipped packet ends at 63048 (66 packets after -312).
      final Float32List input = tone(
        rate: 48000,
        frames: 696 + 3840,
        channels: 1,
        from: 63048 - 696,
      );
      final List<double> out = [];
      for (final ConvertedBlock? block in [
        converter.add(clippedStamp, Float32List.sublistView(input, 0, 696)),
        converter.add(nextStamp, Float32List.sublistView(input, 696)),
        converter.finish(),
      ]) {
        if (block != null) out.addAll(block.samples);
      }
      return Float32List.fromList(out);
    }

    final Float32List exact = range(63048 - 696, 63048);
    expect(exact.length, 63048 + 3840 - 62500);
    for (final (int clipped, int next) in [
      (62400, 63096),
      (62352 + 20, 63048 + 20),
      (62352 - 30, 63048 - 30),
    ]) {
      expect(range(clipped, next), exact, reason: '$clipped, $next');
    }
  });

  test('a clipped block with nothing after it ends on the grid', () {
    final PcmConverter converter = PcmConverter(
      sourceRate: 48000,
      sourceChannels: 1,
      target: const PcmFormat(sampleRate: 48000),
      firstFrame: 62352,
      granule: 960,
      leadIn: 312,
    );
    final Float32List input = tone(
      rate: 48000,
      frames: 696,
      channels: 1,
      from: 62352,
    );
    expect(converter.add(62352 + 20, input), isNull);
    final ConvertedBlock block = converter.finish()!;
    expect(block.first, 62352);
    expect(block.samples, input);
  });

  test('a clipped first block a gap follows is the packet\'s start', () {
    // Media Foundation keeps the first 648 frames of the first Opus packet
    // after a seek (the packet at 62088) and stamps the next packet a
    // millisecond late; the frames it dropped are silence.
    Float32List range(int clippedStamp, int nextStamp) {
      final PcmConverter converter = PcmConverter(
        sourceRate: 48000,
        sourceChannels: 1,
        target: const PcmFormat(sampleRate: 48000),
        firstFrame: 62088,
        granule: 960,
        leadIn: 312,
      );
      final Float32List input = tone(
        rate: 48000,
        frames: 960 + 3840,
        channels: 1,
        from: 62088,
      );
      final List<double> out = [];
      for (final ConvertedBlock? block in [
        converter.add(clippedStamp, Float32List.sublistView(input, 0, 648)),
        converter.add(nextStamp, Float32List.sublistView(input, 960)),
        converter.finish(),
      ]) {
        if (block != null) out.addAll(block.samples);
      }
      return Float32List.fromList(out);
    }

    final Float32List exact = range(62088, 63048);
    expect(exact.length, 960 + 3840);
    expect(exact.sublist(648, 960), everyElement(0));
    for (final (int clipped, int next) in [
      (62088 + 30, 63048 + 48),
      (62088 - 20, 63048 - 40),
    ]) {
      expect(range(clipped, next), exact, reason: '$clipped, $next');
    }
  });

  test('a long first block that begins with a clipped packet is put on the '
      'grid by its end', () {
    // GStreamer's first block after a seek to 62400: the end of the packet
    // at 62088 and the packets after it, stamped with the seek's time.
    final Float32List input = tone(
      rate: 48000,
      frames: 696 + 4 * 960,
      channels: 1,
      from: 62352,
    );
    final PcmConverter converter = PcmConverter(
      sourceRate: 48000,
      sourceChannels: 1,
      target: const PcmFormat(sampleRate: 48000),
      firstFrame: 62500,
      granule: 960,
      leadIn: 312,
    );
    final ConvertedBlock block = converter.add(62400, input)!;
    final Float32List out = Float32List.fromList([
      ...block.samples,
      ...?converter.finish()?.samples,
    ]);
    expect(block.first, 62500);
    expect(out, Float32List.sublistView(input, 62500 - 62352));
  });
}
