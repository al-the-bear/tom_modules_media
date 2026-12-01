/// The check the integration test and the automatic run make: sound and
/// frames out of every fixture and two recordings, verified by the 440 Hz
/// tone, sample-exact ranges and the frame numbers the pictures carry.
library;

import 'dart:io' show ZLibDecoder;
import 'dart:typed_data' show BytesBuilder;
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:tom_media_extract_platform/tom_media_extract_platform.dart';

/// The fixtures of `assets/fixtures/` (see its README): 10 seconds, 320x240,
/// 30 frames a second, a key frame every 2 s, a 440 Hz sine; and two
/// recordings made by `tom_media_capture_camera` (macOS: H.264 and AAC;
/// the Android emulator: H.264 and AMR-NB).
const List<String> fixtures = [
  'h264_aac.mp4',
  'hevc_aac.mov',
  'vp9_opus.webm',
  'h264_aac.mkv',
  'recorded_macos.mp4',
  'recorded_android.mp4',
];

/// What the check found: a report per file, and what failed.
final class ExtractionCheck {
  final Map<String, Object?> report = {};
  final List<String> failures = [];
}

/// The frame number a fixture's frame carries in its top strip: 20 squares
/// of 16x24 pixels in a 320x240 picture, square b white when bit b is set.
///
/// Decoded by Flutter where it can; where it cannot (Windows over SSH has no
/// graphics context) a PNG is decoded here.
Future<int?> frameNumber(Uint8List picture) async {
  final ({int width, int height, Uint8List rgba})? image =
      await _decodeWithFlutter(picture) ?? _decodePng(picture);
  if (image == null) return null;
  final int y = (12 / 240 * image.height).floor();
  int number = 0;
  for (int bit = 0; bit < 20; bit++) {
    final int x = ((bit + 0.5) * 16 / 320 * image.width).floor();
    final int at = (y * image.width + x) * 4;
    final int light = image.rgba[at] + image.rgba[at + 1] + image.rgba[at + 2];
    if (light > 384) number |= 1 << bit;
  }
  return number;
}

Future<({int width, int height, Uint8List rgba})?> _decodeWithFlutter(
  Uint8List picture,
) async {
  try {
    final ui.Codec codec = await ui.instantiateImageCodec(picture);
    final ui.Image image = (await codec.getNextFrame()).image;
    final ByteData? pixels = await image.toByteData();
    final result = pixels == null
        ? null
        : (
            width: image.width,
            height: image.height,
            rgba: pixels.buffer.asUint8List(),
          );
    image.dispose();
    codec.dispose();
    return result;
  } on Object {
    return null;
  }
}

/// An 8-bit RGB or RGBA PNG, as the platforms write them, to RGBA.
({int width, int height, Uint8List rgba})? _decodePng(Uint8List png) {
  if (kIsWeb || png.length < 8 || png[1] != 0x50 || png[2] != 0x4E) return null;
  final ByteData d = ByteData.sublistView(png);
  int at = 8;
  int width = 0;
  int height = 0;
  int channels = 3;
  final BytesBuilder compressed = BytesBuilder(copy: false);
  while (at + 8 <= png.length) {
    final int length = d.getUint32(at);
    final String type = String.fromCharCodes(png.sublist(at + 4, at + 8));
    final int body = at + 8;
    if (type == 'IHDR') {
      width = d.getUint32(body);
      height = d.getUint32(body + 4);
      if (png[body + 8] != 8) return null;
      channels = switch (png[body + 9]) {
        2 => 3,
        6 => 4,
        _ => 0,
      };
      if (channels == 0) return null;
    } else if (type == 'IDAT') {
      compressed.add(Uint8List.sublistView(png, body, body + length));
    } else if (type == 'IEND') {
      break;
    }
    at = body + length + 4;
  }
  final List<int> raw = ZLibDecoder().convert(compressed.takeBytes());
  final int stride = width * channels;
  final Uint8List pixels = Uint8List(stride * height);
  int p = 0;
  for (int row = 0; row < height; row++) {
    final int filter = raw[p++];
    for (int i = 0; i < stride; i++) {
      final int x = raw[p++];
      final int a = i >= channels ? pixels[row * stride + i - channels] : 0;
      final int b = row > 0 ? pixels[(row - 1) * stride + i] : 0;
      final int c = row > 0 && i >= channels
          ? pixels[(row - 1) * stride + i - channels]
          : 0;
      final int value = switch (filter) {
        1 => x + a,
        2 => x + b,
        3 => x + ((a + b) >> 1),
        4 => x + _paeth(a, b, c),
        _ => x,
      };
      pixels[row * stride + i] = value % 256;
    }
  }
  final Uint8List rgba = Uint8List(width * height * 4);
  for (int i = 0; i < width * height; i++) {
    rgba[i * 4] = pixels[i * channels];
    rgba[i * 4 + 1] = pixels[i * channels + 1];
    rgba[i * 4 + 2] = pixels[i * channels + 2];
    rgba[i * 4 + 3] = channels == 4 ? pixels[i * channels + 3] : 255;
  }
  return (width: width, height: height, rgba: rgba);
}

int _paeth(int a, int b, int c) {
  final int p = a + b - c;
  final int pa = (p - a).abs();
  final int pb = (p - b).abs();
  final int pc = (p - c).abs();
  if (pa <= pb && pa <= pc) return a;
  if (pb <= pc) return b;
  return c;
}

/// The frequency (zero crossings) and level of mono [samples].
({double frequency, double rmsDbfs}) describe(Float32List samples, int rate) {
  int crossings = 0;
  double sum = 0;
  for (int i = 0; i < samples.length; i++) {
    sum += samples[i] * samples[i];
    if (i > 0 && (samples[i - 1] < 0) != (samples[i] < 0)) crossings++;
  }
  return (
    frequency: crossings / 2 / (samples.length / rate),
    rmsDbfs: samples.isEmpty
        ? -160
        : 10 * math.log(sum / samples.length + 1e-20) / math.ln10,
  );
}

/// How far, in milliseconds, [samples] (mono, at [rate], claimed to start at
/// [start]) lie from where a sine of [frequency] Hz and phase 0 at time 0
/// would put them: the fixtures' tone. Known modulo one period (2.27 ms).
double phaseErrorMs(
  Float32List samples,
  int rate,
  Duration start, {
  double frequency = 440,
}) {
  double sinSum = 0;
  double cosSum = 0;
  final double t0 = start.inMicroseconds / 1000000;
  for (int i = 0; i < samples.length; i++) {
    final double phase = 2 * math.pi * frequency * (t0 + i / rate);
    sinSum += samples[i] * math.sin(phase);
    cosSum += samples[i] * math.cos(phase);
  }
  // A sine delayed by d is sin(w(t - d)): its phase is -w d.
  double offset = -math.atan2(cosSum, sinSum);
  if (offset > math.pi) offset -= 2 * math.pi;
  if (offset < -math.pi) offset += 2 * math.pi;
  return offset / (2 * math.pi * frequency) * 1000;
}

Future<Float32List> samplesOf(Stream<AudioChunk> sound) async {
  final List<double> all = [];
  await for (final AudioChunk chunk in sound) {
    all.addAll(chunk.samples);
  }
  return Float32List.fromList(all);
}

/// Whether this platform is expected to refuse [file], and why.
bool _mayRefuse(String file, MediaException error) {
  final bool apple =
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.iOS);
  final String detail = '${error.detail}';
  // Apple's AVFoundation opens no WebM and no Matroska (research § 12.1).
  if (apple && (file.endsWith('.webm') || file.endsWith('.mkv'))) return true;
  // GStreamer without its libav and bad plug-ins names what is missing.
  if (detail.contains('missing a plug-in') || detail.contains('missing')) {
    return true;
  }
  // AMR sound: not every platform decodes it.
  if (file == 'recorded_android.mp4') return true;
  return false;
}

Future<ExtractionCheck> runExtractionCheck(MediaExtractor extractor) async {
  final ExtractionCheck check = ExtractionCheck();
  final ExtractorCapabilities can = await extractor.capabilities();
  check.report['capabilities'] = can.toJson();
  for (final String file in fixtures) {
    final Map<String, Object?> out = {};
    check.report[file] = out;
    final ByteData data = await rootBundle.load('assets/fixtures/$file');
    final MediaSource source = MediaSource.bytes(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      name: file,
    );
    final bool fixture = !file.startsWith('recorded');
    Future<void> step(String name, Future<void> Function() body) async {
      final Stopwatch clock = Stopwatch()..start();
      try {
        await body();
        out['${name}Ms'] = clock.elapsedMilliseconds;
      } on MediaException catch (error) {
        out[name] = 'refused: ${error.message} (${error.detail})';
        if (!_mayRefuse(file, error)) {
          check.failures.add('$file $name: $error');
        }
      } on Object catch (error) {
        out[name] = 'failed: $error';
        check.failures.add('$file $name: $error');
      }
    }

    void expect(bool ok, String what) {
      if (!ok) check.failures.add('$file: $what');
    }

    await step('info', () async {
      final MediaInfo info = await extractor.info(source);
      out['info'] = info.toJson();
      expect(info.hasAudio && info.hasVideo, 'audio and video');
      if (fixture) {
        expect(
          (info.duration!.inMilliseconds - 10000).abs() < 100,
          'duration ${info.duration}',
        );
      }
    });

    await step('audio', () async {
      final Float32List whole = await samplesOf(extractor.audio(source));
      out['audioFrames'] = whole.length;
      // On the movie's timeline: the sound tracks' empty edits (76 ms and
      // 47 ms) before the sound, then what it decodes to.
      const Map<String, int> recordings = {
        'recorded_macos.mp4': 49145,
        'recorded_android.mp4': 64432,
      };
      final int? expected = recordings[file];
      if (expected != null) {
        expect(
          whole.length == expected,
          '${whole.length} frames, not $expected',
        );
        // The same sound everywhere: its level, to compare across platforms.
        out['rmsDbfs'] = describe(whole, 16000).rmsDbfs.toStringAsFixed(2);
      }
      if (fixture) {
        expect((whole.length - 160000).abs() < 1600, '${whole.length} frames');
        final tone = describe(
          Float32List.sublistView(whole, 16000, 144000),
          16000,
        );
        out['tone'] = {
          'frequency': tone.frequency.toStringAsFixed(1),
          'rmsDbfs': tone.rmsDbfs.toStringAsFixed(1),
        };
        expect((tone.frequency - 440).abs() < 2, 'tone ${tone.frequency} Hz');
        // Where the tone starts: the phase below sees a shift only modulo
        // one period of the tone, this sees whole periods.
        int onset = 0;
        while (onset < whole.length && whole[onset].abs() < 0.03) {
          onset++;
        }
        out['onsetMs'] = onset / 16;
      }
      // Three seconds from the middle, and the same as two neighbours.
      Future<Float32List> range(int fromMs, int ms) => samplesOf(
        extractor.audio(
          source,
          start: Duration(milliseconds: fromMs),
          duration: Duration(milliseconds: ms),
        ),
      );
      final int length = fixture ? 3000 : 1000;
      final Float32List middle = await range(1500, length);
      final Float32List a = await range(1500, length ~/ 4);
      final Float32List b = await range(
        1500 + length ~/ 4,
        length - length ~/ 4,
      );
      out['rangeFrames'] = middle.length;
      expect(middle.length == length * 16, 'range ${middle.length} frames');
      expect(
        a.length + b.length == middle.length,
        'neighbours ${a.length}+${b.length}',
      );
      double worst = 0;
      for (int i = 0; i < middle.length && i < a.length + b.length; i++) {
        final double v = i < a.length ? a[i] : b[i - a.length];
        worst = math.max(worst, (v - middle[i]).abs());
      }
      out['neighbourDifference'] = worst;
      expect(worst < 0.01, 'neighbours differ by $worst');
      if (fixture) {
        // The samples lie at the times they claim: the tone's phase.
        final double error = phaseErrorMs(
          middle,
          16000,
          const Duration(milliseconds: 1500),
        );
        out['phaseErrorMs'] = double.parse(error.toStringAsFixed(4));
        // ffmpeg places the WebM's and the MKV's a fraction of a
        // millisecond off, from their whole-millisecond times.
        expect(
          error.abs() < 0.1,
          'the range lies ${error.toStringAsFixed(3)} ms off',
        );
      }
    });

    await step('frames', () async {
      if (!fixture) {
        final MediaFrame frame = await extractor.frame(
          source,
          at: const Duration(seconds: 1),
          maxWidth: 320,
        );
        out['frame'] =
            '${frame.width}x${frame.height}, ${frame.bytes.length} bytes';
        expect(frame.width == 320, 'frame width ${frame.width}');
        return;
      }
      final Map<String, Object?> numbers = {};
      for (final (int ms, int wanted) in [
        (1000, 30),
        (3367, 101),
        (7500, 225),
      ]) {
        final MediaFrame frame = await extractor.frame(
          source,
          at: Duration(milliseconds: ms),
          format: MediaImageFormat.png,
        );
        final int? number = await frameNumber(frame.bytes);
        numbers['exact $ms'] = number;
        expect(number == wanted, 'exact frame at $ms ms: $number, not $wanted');
      }
      final MediaFrame key = await extractor.frame(
        source,
        at: const Duration(milliseconds: 3367),
        exact: false,
        format: MediaImageFormat.png,
      );
      final int? keyNumber = await frameNumber(key.bytes);
      numbers['key 3367'] = keyNumber;
      // A browser has no key-frame seek: it gives the frame asked for.
      expect(
        keyNumber != null &&
            (keyNumber % 60 == 0 || (kIsWeb && keyNumber == 101)),
        'key frame $keyNumber is not a key frame',
      );
      final List<MediaFrame> strip = await extractor.thumbnails(
        source,
        count: 5,
      );
      numbers['strip'] = [for (final f in strip) '${f.width}x${f.height}'];
      expect(strip.length == 5 && strip.every((f) => f.width == 160), 'strip');
      out['frames'] = numbers;
    });
  }
  check.report['failures'] = check.failures;
  return check;
}
