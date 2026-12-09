/// What the extraction fixtures carry, read back: the frame number a
/// picture shows, the tone's frequency and level, and where the samples lie
/// against the tone. The check holds an extractor's output to these; a
/// screen shows them.
library;

import 'dart:io' show ZLibDecoder;
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:tom_media_extract/tom_media_extract.dart';

/// The frame number a fixture's frame carries in its top strip: 20 squares
/// of 16x24 pixels in a 320x240 picture, square b white when bit b is set
/// (`assets/extract/README.md`). Null when [picture] does not decode.
///
/// Decoded by Flutter where it can; where it cannot (Windows over SSH has no
/// graphics context) a PNG is decoded here, so the check runs headless too.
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

/// The frequency (by zero crossings) and the level of mono [samples] at
/// [rate] frames a second: the fixtures carry a 440 Hz tone, so this says
/// whether the sound came back as it went in.
({double frequency, double rmsDbfs}) toneOf(Float32List samples, int rate) {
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
/// would put them: the fixtures' tone. A range an extractor answers is
/// exact to the sample only when this is near 0. Known modulo one period
/// (2.27 ms at 440 Hz).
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

/// Every sample of [sound], one after the other: an extractor answers sound
/// as chunks, the measures above take it whole.
Future<Float32List> samplesOf(Stream<AudioChunk> sound) async {
  final List<double> all = [];
  await for (final AudioChunk chunk in sound) {
    all.addAll(chunk.samples);
  }
  return Float32List.fromList(all);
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
