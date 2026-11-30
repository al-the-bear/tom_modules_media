/// WAV files written by this package from the raw sample stream.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:tom_media_model/tom_media_model.dart';

import 'host.dart';

/// The 44 bytes that open a 16-bit PCM WAV file of [dataBytes] bytes of
/// sound in [format].
Uint8List wavHeader(PcmFormat format, int dataBytes) {
  final int blockAlign = format.channels * 2;
  final ByteData header = ByteData(44);
  void tag(int offset, String text) {
    for (int i = 0; i < 4; i++) {
      header.setUint8(offset + i, text.codeUnitAt(i));
    }
  }

  tag(0, 'RIFF');
  header.setUint32(4, 36 + dataBytes, Endian.little);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  header.setUint32(16, 16, Endian.little);
  header.setUint16(20, 1, Endian.little);
  header.setUint16(22, format.channels, Endian.little);
  header.setUint32(24, format.sampleRate, Endian.little);
  header.setUint32(28, format.sampleRate * blockAlign, Endian.little);
  header.setUint16(32, blockAlign, Endian.little);
  header.setUint16(34, 16, Endian.little);
  tag(36, 'data');
  header.setUint32(40, dataBytes, Endian.little);
  return header.buffer.asUint8List();
}

/// Cuts a stream of 16-bit little-endian bytes into whole sample frames: a
/// platform hands out pieces of any length, a chunk holds whole frames, so
/// what is left over waits for the next piece.
final class Pcm16Framer {
  Pcm16Framer(this.format);

  /// The format of the bytes; a platform that adjusts it after the start
  /// says so, and [format] follows.
  PcmFormat format;

  final BytesBuilder _rest = BytesBuilder(copy: false);
  int _frames = 0;

  /// The sample frames passed on so far.
  int get frames => _frames;

  /// The time the frames passed on so far take.
  Duration get duration => format.durationOf(_frames);

  /// The whole frames in what has arrived, as a chunk that starts where the
  /// previous one ended; null while less than one frame has arrived.
  AudioChunk? add(Uint8List bytes) {
    _rest.add(bytes);
    final int frameBytes = format.channels * 2;
    final int available = _rest.length;
    final int whole = available - available % frameBytes;
    if (whole == 0) return null;
    final Uint8List all = _rest.takeBytes();
    if (whole < all.length) _rest.add(Uint8List.sublistView(all, whole));
    final AudioChunk chunk = AudioChunk.fromInt16Bytes(
      Uint8List.sublistView(all, 0, whole),
      format: format,
      start: format.durationOf(_frames),
    );
    _frames += whole ~/ frameBytes;
    return chunk;
  }
}

/// A WAV held in memory: what the browser records into, and what a test
/// reads back.
final class MemoryWavSink implements WavSink {
  MemoryWavSink({this.name = 'recording.wav'});

  /// The name the recording's source carries.
  final String name;

  final BytesBuilder _data = BytesBuilder(copy: true);
  bool _closed = false;

  /// The bytes of sound written so far.
  int get length => _data.length;

  @override
  void add(Uint8List pcm16) {
    if (_closed) throw StateError('The WAV is closed.');
    _data.add(pcm16);
  }

  @override
  Future<MediaSource> close(PcmFormat format) async {
    _closed = true;
    final Uint8List data = _data.takeBytes();
    final BytesBuilder file = BytesBuilder(copy: false)
      ..add(wavHeader(format, data.length))
      ..add(data);
    return MediaSource.bytes(
      file.takeBytes(),
      name: name,
      mimeType: AudioFileFormat.wav.mimeType,
    );
  }

  @override
  Future<void> discard() async {
    _closed = true;
    _data.clear();
  }
}

/// The loudest sample of [chunk] in decibels below full scale;
/// [AudioLevel.floorDbfs] for silence.
double peakDbfs(AudioChunk chunk) {
  double peak = 0;
  for (final double sample in chunk.samples) {
    final double magnitude = sample.abs();
    if (magnitude > peak) peak = magnitude;
  }
  if (peak <= 0) return AudioLevel.floorDbfs;
  final double dbfs = 20 * math.log(peak) / math.ln10;
  return dbfs < AudioLevel.floorDbfs ? AudioLevel.floorDbfs : dbfs;
}
