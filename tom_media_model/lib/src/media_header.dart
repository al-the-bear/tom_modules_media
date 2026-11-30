/// What a media file's header says about it: the container, the codecs, the
/// duration, the sound's rate and channels and the picture's size.
///
/// A recorder reads its own result back with this, since a platform records
/// what its device has and not always what was asked for.
library;

import 'dart:convert';
import 'dart:typed_data';

/// Bytes read at an offset: a file read piece by piece, or bytes in memory.
abstract interface class MediaByteReader {
  /// The number of bytes there are.
  int get length;

  /// Up to [count] bytes from [offset]; fewer at the end.
  Future<Uint8List> read(int offset, int count);
}

/// A [MediaByteReader] over bytes in memory.
final class MemoryMediaByteReader implements MediaByteReader {
  MemoryMediaByteReader(this.bytes);

  final Uint8List bytes;

  @override
  int get length => bytes.length;

  @override
  Future<Uint8List> read(int offset, int count) async {
    if (offset >= bytes.length) return Uint8List(0);
    final int end = offset + count > bytes.length
        ? bytes.length
        : offset + count;
    return Uint8List.sublistView(bytes, offset, end);
  }
}

/// The containers [readMediaHeader] recognises.
enum MediaContainer {
  wav('audio/wav'),
  mp4('video/mp4'),
  flac('audio/flac'),
  ogg('audio/ogg'),
  webm('video/webm');

  const MediaContainer(this.mimeType);

  /// The container's media type; [MediaHeaderFacts.mimeType] narrows it to
  /// `audio/` when there is no picture.
  final String mimeType;
}

/// What a header says. A field the header does not state is null.
final class MediaHeaderFacts {
  const MediaHeaderFacts({
    required this.container,
    this.duration,
    this.audioCodec,
    this.sampleRate,
    this.channels,
    this.videoCodec,
    this.width,
    this.height,
  });

  final MediaContainer container;

  /// How long the media is, where the header says it.
  final Duration? duration;

  /// The sound's codec: `pcm`, `aac`, `opus`, `flac`; null without sound or
  /// where the header does not name it.
  final String? audioCodec;

  final int? sampleRate;
  final int? channels;

  /// The picture's codec: `avc1`, `hvc1`, ...; null without a picture.
  final String? videoCodec;

  final int? width;
  final int? height;

  /// Whether the header names a picture track.
  bool get hasVideo => videoCodec != null || (width ?? 0) > 0;

  /// The media type: `audio/mp4` for an MPEG-4 file with sound alone,
  /// `video/mp4` with a picture; `audio/webm` or `video/webm` likewise.
  String get mimeType => switch (container) {
    MediaContainer.mp4 => hasVideo ? 'video/mp4' : 'audio/mp4',
    MediaContainer.webm => hasVideo ? 'video/webm' : 'audio/webm',
    _ => container.mimeType,
  };

  @override
  String toString() =>
      'MediaHeaderFacts(${container.name}, $duration, '
      'audio: $audioCodec $sampleRate Hz x$channels, '
      'video: $videoCodec ${width}x$height)';
}

/// Reads the header of [reader]'s bytes; null when the container is none of
/// [MediaContainer], or the header is cut short.
Future<MediaHeaderFacts?> readMediaHeader(MediaByteReader reader) async {
  final Uint8List head = await reader.read(0, 64);
  if (head.length < 12) return null;
  final String magic = latin1.decode(head.sublist(0, 4));
  try {
    if (magic == 'RIFF' && latin1.decode(head.sublist(8, 12)) == 'WAVE') {
      return await _wav(reader);
    }
    if (magic == 'fLaC') return await _flac(reader);
    if (magic == 'OggS') return await _ogg(reader, head);
    if (head[0] == 0x1A &&
        head[1] == 0x45 &&
        head[2] == 0xDF &&
        head[3] == 0xA3) {
      return const MediaHeaderFacts(container: MediaContainer.webm);
    }
    if (latin1.decode(head.sublist(4, 8)) == 'ftyp') return await _mp4(reader);
  } on RangeError {
    return null;
  }
  return null;
}

int _u16le(Uint8List b, int o) => b[o] | b[o + 1] << 8;
int _u32le(Uint8List b, int o) =>
    b[o] | b[o + 1] << 8 | b[o + 2] << 16 | b[o + 3] << 24;
int _u16be(Uint8List b, int o) => b[o] << 8 | b[o + 1];
int _u32be(Uint8List b, int o) =>
    b[o] << 24 | b[o + 1] << 16 | b[o + 2] << 8 | b[o + 3];
int _u64be(Uint8List b, int o) => _u32be(b, o) * 0x100000000 + _u32be(b, o + 4);
String _tag(Uint8List b, int o) => latin1.decode(b.sublist(o, o + 4));

Duration _seconds(num value) =>
    Duration(microseconds: (value * Duration.microsecondsPerSecond).round());

Future<MediaHeaderFacts?> _wav(MediaByteReader reader) async {
  int offset = 12;
  int? format;
  int? channels;
  int? rate;
  int? bits;
  while (offset + 8 <= reader.length) {
    final Uint8List chunk = await reader.read(offset, 8);
    if (chunk.length < 8) break;
    final String id = _tag(chunk, 0);
    int size = _u32le(chunk, 4);
    if (id == 'fmt ') {
      final Uint8List fmt = await reader.read(offset + 8, 16);
      format = _u16le(fmt, 0);
      channels = _u16le(fmt, 2);
      rate = _u32le(fmt, 4);
      bits = _u16le(fmt, 14);
    } else if (id == 'data') {
      // A file whose writer died before it wrote the length says 0 or
      // 0xFFFFFFFF: the data is then everything that follows.
      final int left = reader.length - offset - 8;
      if (size == 0 || size == 0xFFFFFFFF || size > left) size = left;
      if (channels == null || rate == null || bits == null) return null;
      final int frameBytes = channels * (bits ~/ 8);
      return MediaHeaderFacts(
        container: MediaContainer.wav,
        audioCodec: format == 3 ? 'float' : 'pcm',
        sampleRate: rate,
        channels: channels,
        duration: frameBytes == 0 || rate == 0
            ? null
            : _seconds(size / frameBytes / rate),
      );
    }
    offset += 8 + size + (size.isOdd ? 1 : 0);
  }
  return null;
}

Future<MediaHeaderFacts?> _flac(MediaByteReader reader) async {
  final Uint8List b = await reader.read(4, 38);
  if (b.length < 38 || (b[0] & 0x7F) != 0) return null;
  // STREAMINFO: 20 bits of rate, 3 of channels - 1, 5 of bits - 1, 36 of
  // the total number of sample frames.
  const int s = 4 + 10;
  final int rate = b[s] << 12 | b[s + 1] << 4 | b[s + 2] >> 4;
  final int channels = ((b[s + 2] >> 1) & 0x07) + 1;
  final int total = (b[s + 3] & 0x0F) * 0x100000000 + _u32be(b, s + 4);
  return MediaHeaderFacts(
    container: MediaContainer.flac,
    audioCodec: 'flac',
    sampleRate: rate,
    channels: channels,
    duration: total == 0 || rate == 0 ? null : _seconds(total / rate),
  );
}

Future<MediaHeaderFacts?> _ogg(MediaByteReader reader, Uint8List head) async {
  // The first page holds the identification header right after its segment
  // table.
  final int segments = head[26];
  final int body = 27 + segments;
  final Uint8List id = await reader.read(body, 19);
  if (id.length < 19 || latin1.decode(id.sublist(0, 8)) != 'OpusHead') {
    return const MediaHeaderFacts(container: MediaContainer.ogg);
  }
  final int channels = id[9];
  final int preSkip = _u16le(id, 10);
  final int inputRate = _u32le(id, 12);
  // The last page's granule position counts 48 kHz samples from the start.
  final int tailStart = reader.length > 65536 ? reader.length - 65536 : 0;
  final Uint8List tail = await reader.read(
    tailStart,
    reader.length - tailStart,
  );
  Duration? duration;
  for (int i = tail.length - 27; i >= 0; i--) {
    if (tail[i] == 0x4F &&
        tail[i + 1] == 0x67 &&
        tail[i + 2] == 0x67 &&
        tail[i + 3] == 0x53) {
      final int granule =
          _u32le(tail, i + 6) + _u32le(tail, i + 10) * 0x100000000;
      if (granule > preSkip) duration = _seconds((granule - preSkip) / 48000);
      break;
    }
  }
  return MediaHeaderFacts(
    container: MediaContainer.ogg,
    audioCodec: 'opus',
    sampleRate: inputRate == 0 ? 48000 : inputRate,
    channels: channels,
    duration: duration,
  );
}

/// The boxes of an MPEG-4 file this reader enters to reach the track
/// descriptions.
const Set<String> _containerBoxes = {'moov', 'trak', 'mdia', 'minf', 'stbl'};

Future<MediaHeaderFacts?> _mp4(MediaByteReader reader) async {
  // Find the movie box among the top-level boxes; it may follow the media
  // data, as AVFoundation writes it.
  int offset = 0;
  Uint8List? moov;
  while (offset + 8 <= reader.length) {
    final Uint8List h = await reader.read(offset, 16);
    if (h.length < 8) break;
    int size = _u32be(h, 0);
    int header = 8;
    if (size == 1 && h.length >= 16) {
      size = _u64be(h, 8);
      header = 16;
    } else if (size == 0) {
      size = reader.length - offset;
    }
    if (size < header) return null;
    if (_tag(h, 4) == 'moov') {
      moov = await reader.read(offset + header, size - header);
      break;
    }
    offset += size;
  }
  if (moov == null) return null;

  Duration? duration;
  String? audioCodec;
  String? videoCodec;
  int? sampleRate;
  int? channels;
  int? width;
  int? height;
  String? handler;

  void walk(Uint8List b, int start, int end) {
    int o = start;
    while (o + 8 <= end) {
      final int size = _u32be(b, o);
      if (size < 8 || o + size > end) return;
      final String type = _tag(b, o + 4);
      final int body = o + 8;
      if (type == 'trak') handler = null;
      if (_containerBoxes.contains(type)) {
        walk(b, body, o + size);
      } else if (type == 'mvhd') {
        final int version = b[body];
        final int timescale = version == 1
            ? _u32be(b, body + 20)
            : _u32be(b, body + 12);
        final int length = version == 1
            ? _u64be(b, body + 24)
            : _u32be(b, body + 16);
        if (timescale > 0) duration = _seconds(length / timescale);
      } else if (type == 'hdlr') {
        handler = _tag(b, body + 8);
      } else if (type == 'stsd') {
        // Version and flags, the entry count, then the first sample entry.
        final int entry = body + 8;
        final String codec = _tag(b, entry + 4);
        final int e = entry + 8;
        if (handler == 'soun') {
          audioCodec = switch (codec) {
            'mp4a' => 'aac',
            'Opus' => 'opus',
            'fLaC' => 'flac',
            _ => codec,
          };
          channels = _u16be(b, e + 16);
          sampleRate = _u32be(b, e + 24) >> 16;
        } else if (handler == 'vide') {
          videoCodec = codec;
          width ??= _u16be(b, e + 24);
          height ??= _u16be(b, e + 26);
        }
      } else if (type == 'tkhd') {
        // The display size, 16.16 fixed point, ends the track header.
        final int w = _u32be(b, o + size - 8) >> 16;
        final int h = _u32be(b, o + size - 4) >> 16;
        if (w > 0 && h > 0) {
          width = w;
          height = h;
        }
      }
      o += size;
    }
  }

  walk(moov, 0, moov.length);
  return MediaHeaderFacts(
    container: MediaContainer.mp4,
    duration: duration,
    audioCodec: audioCodec,
    sampleRate: sampleRate,
    channels: channels,
    videoCodec: videoCodec,
    width: width,
    height: height,
  );
}
