/// A platform that decodes a scripted sound and pictures, for tests.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart' show PlatformException;
import 'package:tom_media_model/tom_media_model.dart';

import 'backend.dart';

/// An [ExtractBackend] whose media is a sine of [frequency] at
/// [sampleRate] in [channels] channels, [duration] long, decoded the way
/// real decoders do it: from the packet before the position asked, in
/// blocks of uneven length ([packetFrames] times 1 to 3), each placed by its
/// position.
///
/// A frame is 8 bytes holding the frame's time in microseconds; key frames
/// come every [keyInterval].
final class FakeExtractBackend implements ExtractBackend {
  FakeExtractBackend({
    this.sampleRate = 44100,
    this.channels = 2,
    this.frequency = 440,
    this.amplitude = 0.5,
    this.duration = const Duration(seconds: 10),
    this.packetFrames = 1024,
    this.frameRate = 30,
    this.keyInterval = const Duration(seconds: 2),
    this.convertsRate = false,
    this.hasFiles = true,
    this.requirements = const [],
    this.unavailable,
    this.statedEnd,
  });

  final int sampleRate;
  final int channels;
  final double frequency;
  final double amplitude;
  final Duration duration;
  final int packetFrames;
  final int frameRate;
  final Duration keyInterval;

  /// Whether the platform decodes to the rate asked for, as AVFoundation
  /// and GStreamer do; else it gives [sampleRate], as MediaCodec does.
  final bool convertsRate;

  @override
  final bool hasFiles;

  final List<String> requirements;
  final String? unavailable;

  /// Where the file says the sound ends; the decoder runs on past it, by
  /// the codec's padding, to [duration].
  final Duration? statedEnd;

  /// Locations that fail with `unsupported` and this reason.
  final Map<String, String> unsupported = {};

  /// The calls made, by name.
  final List<String> calls = [];

  /// The WAV files written, by path: header and samples.
  final Map<String, Uint8List> files = {};

  /// Handles still open.
  final Set<int> open = {};

  int _next = 1;
  final Map<int, ({int rate, int position, int end})> _audio = {};
  final Map<int, ({String path, BytesBuilder data})> _wav = {};

  void _mayRead(String location) {
    final String? reason = unsupported[location];
    if (reason != null) {
      throw PlatformException(code: 'unsupported', message: reason);
    }
  }

  @override
  Future<BackendCapabilities> capabilities() async {
    calls.add('capabilities');
    return (
      requirements: requirements,
      streamsLongMedia: true,
      unavailable: unavailable,
    );
  }

  @override
  Future<String> locate(MediaSource source) async => switch (source) {
    MediaFileSource(:final String path) => path,
    MediaUrlSource(:final Uri uri) => '$uri',
    MediaBytesSource(:final String? name) => 'staged/${name ?? 'media'}',
  };

  @override
  Future<Map<String, Object?>> info(String location) async {
    calls.add('info');
    _mayRead(location);
    return {
      'hasAudio': true,
      'hasVideo': true,
      'durationUs': duration.inMicroseconds,
      'container': 'mp4',
      'audioCodec': 'aac',
      'sampleRate': sampleRate,
      'channels': channels,
      'videoCodec': 'avc1',
      'width': 320,
      'height': 240,
      'frameRate': frameRate.toDouble(),
    };
  }

  @override
  Future<AudioOpened> audioOpen(
    String location, {
    required Duration start,
    required int sampleRate,
  }) async {
    calls.add('audioOpen');
    _mayRead(location);
    final int rate = convertsRate ? sampleRate : this.sampleRate;
    final int handle = _next++;
    // A decoder starts on the packet before the position.
    final int wanted = (start.inMicroseconds * rate) ~/ 1000000;
    final int packet = (packetFrames * rate) ~/ this.sampleRate;
    _audio[handle] = (
      rate: rate,
      position: wanted - wanted % packet,
      end: (duration.inMicroseconds * rate) ~/ 1000000,
    );
    open.add(handle);
    return (
      handle: handle,
      sampleRate: rate,
      channels: channels,
      granule: convertsRate ? null : packetFrames,
      leadIn: 0,
      end: statedEnd == null
          ? null
          : (statedEnd!.inMicroseconds * rate) ~/ 1000000,
    );
  }

  @override
  Future<AudioBlock?> audioRead(int handle, {required int frames}) async {
    calls.add('audioRead');
    final reader = _audio[handle]!;
    if (reader.position >= reader.end) return null;
    // Blocks of 1 to 3 packets, whatever was asked.
    final int packet = (packetFrames * reader.rate) ~/ sampleRate;
    final int count = math.min(
      packet * (1 + reader.position ~/ packet % 3),
      reader.end - reader.position,
    );
    final Float32List samples = Float32List(count * channels);
    for (int f = 0; f < count; f++) {
      final double t = (reader.position + f) / reader.rate;
      final double value = amplitude * math.sin(2 * math.pi * frequency * t);
      for (int c = 0; c < channels; c++) {
        samples[f * channels + c] = value;
      }
    }
    final AudioBlock block = (position: reader.position, samples: samples);
    _audio[handle] = (
      rate: reader.rate,
      position: reader.position + count,
      end: reader.end,
    );
    return block;
  }

  @override
  Future<void> audioClose(int handle) async {
    calls.add('audioClose');
    _audio.remove(handle);
    open.remove(handle);
  }

  @override
  Future<int> framesOpen(String location) async {
    calls.add('framesOpen');
    _mayRead(location);
    final int handle = _next++;
    open.add(handle);
    return handle;
  }

  @override
  Future<FrameRead> frameAt(
    int handle, {
    required Duration time,
    required bool exact,
    int? maxWidth,
    required MediaImageFormat format,
  }) async {
    calls.add('frameAt');
    final int frame = (time.inMicroseconds * frameRate) ~/ 1000000;
    final int keyFrames = keyInterval.inMicroseconds * frameRate ~/ 1000000;
    final int shown = exact ? frame : frame - frame % keyFrames;
    final Duration at = Duration(microseconds: shown * 1000000 ~/ frameRate);
    final ByteData bytes = ByteData(8)..setInt64(0, at.inMicroseconds);
    final int width = maxWidth != null && maxWidth < 320 ? maxWidth : 320;
    return (
      bytes: bytes.buffer.asUint8List(),
      width: width,
      height: width * 240 ~/ 320,
      time: at,
    );
  }

  @override
  Future<void> framesClose(int handle) async {
    calls.add('framesClose');
    open.remove(handle);
  }

  @override
  Future<int> wavOpen(String path) async {
    calls.add('wavOpen');
    final int handle = _next++;
    _wav[handle] = (path: path, data: BytesBuilder(copy: true));
    files[path] = Uint8List(0);
    open.add(handle);
    return handle;
  }

  @override
  Future<void> wavWrite(int handle, Uint8List pcm16) async =>
      _wav[handle]!.data.add(pcm16);

  @override
  Future<int> wavClose(int handle, PcmFormat format) async {
    calls.add('wavClose');
    open.remove(handle);
    final wav = _wav.remove(handle)!;
    final Uint8List data = wav.data.takeBytes();
    final String path = wav.path;
    final ByteData header = ByteData(44);
    header.setUint32(40, data.length, Endian.little);
    files[path] = Uint8List.fromList([...header.buffer.asUint8List(), ...data]);
    return 44 + data.length;
  }
}
