/// The sound of a WebM or Matroska file, packet by packet.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:tom_media_model/tom_media_model.dart';

import 'demuxer.dart';

// Element ids, with their length marker, as the Matroska specification
// writes them.
const int _segment = 0x18538067;
const int _seekHead = 0x114D9B74;
const int _seek = 0x4DBB;
const int _seekId = 0x53AB;
const int _seekPosition = 0x53AC;
const int _info = 0x1549A966;
const int _timecodeScale = 0x2AD7B1;
const int _durationId = 0x4489;
const int _tracks = 0x1654AE6B;
const int _trackEntry = 0xAE;
const int _trackNumberId = 0xD7;
const int _trackType = 0x83;
const int _codecId = 0x86;
const int _codecPrivate = 0x63A2;
const int _codecDelay = 0x56AA;
const int _audio = 0xE1;
const int _samplingFrequency = 0xB5;
const int _channelsId = 0x9F;
const int _cues = 0x1C53BB6B;
const int _cuePoint = 0xBB;
const int _cueTime = 0xB3;
const int _cueTrackPositions = 0xB7;
const int _cueClusterPosition = 0xF1;
const int _clusterId = 0x1F43B675;
const int _clusterTimecode = 0xE7;
const int _simpleBlock = 0xA3;
const int _blockGroup = 0xA0;
const int _blockId = 0xA1;
const int _discardPadding = 0x75A2;

/// The elements that may follow a cluster at the segment's level: an
/// unknown-size cluster ends where one of them begins.
const Set<int> _topLevel = {
  _clusterId,
  _cues,
  _seekHead,
  _info,
  _tracks,
  0x1254C367, // Tags
  0x1043A770, // Chapters
  0x1941A469, // Attachments
};

/// An element's header: its id, the size of its content (null when the
/// writer did not know it, as a browser recording a stream does not), and
/// where the content starts.
typedef _Header = ({int id, int? size, int data});

/// Reads the sound track of a WebM or Matroska file: Opus, Vorbis, AAC,
/// FLAC or MP3. Seeks through the cues where the file has them, and reads
/// the clusters from the start where it does not (a browser's own recording
/// has neither cues nor sizes).
final class WebmAudioDemuxer implements AudioDemuxer {
  WebmAudioDemuxer._(
    this._reader,
    this.container,
    this.track,
    this.duration,
    this._trackNumber,
    this._codecDelayTime,
    this._scale,
    this._segmentData,
    this._firstCluster,
    this._cuePoints,
  );

  /// Reads the segment's head (information, tracks, cues) of [reader].
  static Future<WebmAudioDemuxer> open(MediaByteReader source) async {
    final _Buffered reader = _Buffered(source);
    final _Header? ebml = await reader.header(0);
    if (ebml == null || ebml.size == null) {
      throw const MediaUnsupported('The file has no EBML header.');
    }
    String docType = 'webm';
    await reader.forChildren(ebml.data, ebml.size!, (child) async {
      if (child.id == 0x4282 && child.size != null) {
        docType = latin1.decode(await reader.read(child.data, child.size!));
      }
      return true;
    });
    final _Header? segment = await reader.header(ebml.data + ebml.size!);
    if (segment == null || segment.id != _segment) {
      throw const MediaUnsupported('The file has no Matroska segment.');
    }
    int scale = 1000000;
    double? durationTicks;
    ({DemuxedAudioTrack track, int number, Duration delay})? audio;
    int? firstCluster;
    int? cuesAt;
    final List<({Duration time, int position})> cues = [];
    final int segmentEnd = segment.size == null
        ? source.length
        : segment.data + segment.size!;
    int at = segment.data;
    while (at < segmentEnd) {
      final _Header? h = await reader.header(at);
      if (h == null) break;
      switch (h.id) {
        case _info:
          await reader.forChildren(h.data, h.size!, (c) async {
            if (c.id == _timecodeScale) scale = await reader.uint(c);
            if (c.id == _durationId) durationTicks = await reader.float(c);
            return true;
          });
        case _tracks:
          audio = await _audioTrack(reader, h);
        case _seekHead:
          await reader.forChildren(h.data, h.size!, (seek) async {
            if (seek.id != _seek) return true;
            int? id;
            int? position;
            await reader.forChildren(seek.data, seek.size!, (c) async {
              if (c.id == _seekId) id = await reader.uint(c);
              if (c.id == _seekPosition) position = await reader.uint(c);
              return true;
            });
            if (id == _cues && position != null) {
              cuesAt = segment.data + position!;
            }
            return true;
          });
        case _cues:
          cuesAt = at;
        case _clusterId:
          firstCluster = at;
      }
      if (firstCluster != null || h.size == null) break;
      at = h.data + h.size!;
    }
    final ({DemuxedAudioTrack track, int number, Duration delay})? found =
        audio;
    if (found == null) {
      throw const MediaUnsupported('The file has no sound track.');
    }
    if (cuesAt != null) {
      final _Header? h = await reader.header(cuesAt!);
      if (h != null && h.id == _cues && h.size != null) {
        await reader.forChildren(h.data, h.size!, (point) async {
          if (point.id != _cuePoint) return true;
          int? time;
          int? position;
          await reader.forChildren(point.data, point.size!, (c) async {
            if (c.id == _cueTime) time = await reader.uint(c);
            if (c.id == _cueTrackPositions) {
              await reader.forChildren(c.data, c.size!, (p) async {
                if (p.id == _cueClusterPosition) {
                  position = await reader.uint(p);
                }
                return true;
              });
            }
            return true;
          });
          if (time != null && position != null) {
            cues.add((
              time: Duration(microseconds: time! * scale ~/ 1000),
              position: segment.data + position!,
            ));
          }
          return true;
        });
      }
    }
    return WebmAudioDemuxer._(
      source,
      docType == 'webm' ? 'webm' : 'matroska',
      found.track,
      durationTicks == null
          ? null
          : Duration(microseconds: (durationTicks! * scale / 1000).round()),
      found.number,
      found.delay,
      scale,
      segment.data,
      firstCluster ?? at,
      cues,
    );
  }

  static Future<({DemuxedAudioTrack track, int number, Duration delay})?>
  _audioTrack(_Buffered reader, _Header tracks) async {
    ({DemuxedAudioTrack track, int number, Duration delay})? found;
    await reader.forChildren(tracks.data, tracks.size!, (entry) async {
      if (entry.id != _trackEntry) return true;
      int? number;
      int? type;
      String? codec;
      Uint8List? private;
      double rate = 0;
      int channels = 1;
      int delay = 0;
      await reader.forChildren(entry.data, entry.size!, (c) async {
        switch (c.id) {
          case _codecDelay:
            delay = await reader.uint(c);
          case _trackNumberId:
            number = await reader.uint(c);
          case _trackType:
            type = await reader.uint(c);
          case _codecId:
            codec = latin1.decode(await reader.read(c.data, c.size!));
          case _codecPrivate:
            private = Uint8List.fromList(await reader.read(c.data, c.size!));
          case _audio:
            await reader.forChildren(c.data, c.size!, (a) async {
              if (a.id == _samplingFrequency) rate = await reader.float(a);
              if (a.id == _channelsId) channels = await reader.uint(a);
              return true;
            });
        }
        return true;
      });
      if (type != 2 || number == null || codec == null) return true;
      found = (
        track: _describe(codec!, rate.round(), channels, private),
        number: number!,
        delay: Duration(microseconds: delay ~/ 1000),
      );
      return false;
    });
    return found;
  }

  static DemuxedAudioTrack _describe(
    String codec,
    int rate,
    int channels,
    Uint8List? private,
  ) {
    if (codec == 'A_OPUS') {
      return DemuxedAudioTrack(
        codec: 'opus',
        sampleRate: 48000,
        channels: channels,
        description: private,
      );
    }
    if (codec == 'A_VORBIS') {
      return DemuxedAudioTrack(
        codec: 'vorbis',
        sampleRate: rate,
        channels: channels,
        description: private,
      );
    }
    if (codec == 'A_FLAC') {
      return DemuxedAudioTrack(
        codec: 'flac',
        sampleRate: rate,
        channels: channels,
        description: private,
      );
    }
    if (codec.startsWith('A_MPEG/L3')) {
      return DemuxedAudioTrack(
        codec: 'mp3',
        sampleRate: rate,
        channels: channels,
      );
    }
    if (codec.startsWith('A_AAC')) {
      if (private == null || private.isEmpty) {
        throw const MediaUnsupported(
          'The AAC track has no AudioSpecificConfig.',
        );
      }
      int objectType = private[0] >> 3;
      if (objectType == 31 && private.length > 1) {
        objectType = 32 + (((private[0] & 7) << 3) | (private[1] >> 5));
      }
      return DemuxedAudioTrack(
        codec: 'mp4a.40.$objectType',
        sampleRate: rate,
        channels: channels,
        description: private,
      );
    }
    // Named as the file names it; a decoder that does not know the name says
    // so when asked.
    return DemuxedAudioTrack(
      codec: codec,
      sampleRate: rate,
      channels: channels,
    );
  }

  final MediaByteReader _reader;

  @override
  final String container;

  @override
  final DemuxedAudioTrack track;

  @override
  final Duration? duration;

  final int _trackNumber;

  /// The codec's delay the track states: samples to drop from its start
  /// (AAC's priming, Opus's pre-skip), taken off every packet's time.
  final Duration _codecDelayTime;

  @override
  Duration get leadIn => _codecDelayTime;

  @override
  Duration get delay => Duration.zero;

  @override
  int get editCount => 0;

  @override
  Future<Duration?> mediaEnd() async {
    // The padding is marked on the last block; without cues finding it
    // would mean reading the whole file.
    if (_cuePoints.isEmpty) return null;
    PacketData? marked;
    await for (final List<PacketData> batch in packets(
      start: _cuePoints.last.time,
    )) {
      for (final PacketData p in batch) {
        if (p.packet.discardEnd != null) marked = p;
      }
    }
    final PacketData? last = marked;
    if (last == null) return null;
    final int? opusFrames = track.codec == 'opus'
        ? opusPacketFrames(last.data)
        : null;
    if (opusFrames == null) {
      final Duration? length = last.packet.duration;
      if (length == null) return null;
      return last.packet.timestamp + length - last.packet.discardEnd!;
    }
    // The block's time is in whole milliseconds; Opus's packets lie on a
    // grid of their length that starts the pre-skip before the media.
    int at = (last.packet.timestamp.inMicroseconds * 48 / 1000).round();
    final int delay = (_codecDelayTime.inMicroseconds * 48 / 1000).round();
    final int off = (at + delay) % opusFrames;
    if (off <= 49) {
      at -= off;
    } else if (opusFrames - off <= 49) {
      at += opusFrames - off;
    }
    final int discard = (last.packet.discardEnd!.inMicroseconds * 48 / 1000)
        .round();
    return Duration(
      microseconds: ((at + opusFrames - discard) * 1000000 / 48000).round(),
    );
  }

  /// Nanoseconds per timecode tick.
  final int _scale;

  // ignore: unused_field
  final int _segmentData;
  final int _firstCluster;
  final List<({Duration time, int position})> _cuePoints;

  /// Whether the file has cues to seek with.
  bool get hasCues => _cuePoints.isNotEmpty;

  @override
  Stream<List<PacketData>> packets({Duration start = Duration.zero}) async* {
    final _Buffered reader = _Buffered(_reader);
    // A cue points at the cluster that begins at a video key frame; the
    // sound playing at that time may lie in the cluster before. So the
    // reading starts one cue earlier than the last one at or before [start].
    int at = _firstCluster;
    int last = -1;
    for (int i = 0; i < _cuePoints.length; i++) {
      if (_cuePoints[i].time <= start) last = i;
    }
    if (last > 0) at = _cuePoints[last - 1].position;
    // The last packet that starts at or before [start] is kept; earlier
    // ones are dropped.
    DemuxedPacket? before;
    bool started = start <= Duration.zero;
    while (at < _reader.length) {
      final _Header? h = await reader.header(at);
      if (h == null) break;
      if (h.id != _clusterId) {
        if (h.size == null) break;
        at = h.data + h.size!;
        continue;
      }
      final ({List<DemuxedPacket> packets, int end}) cluster = await _cluster(
        reader,
        h,
      );
      at = cluster.end;
      List<DemuxedPacket> keep = cluster.packets;
      if (!started) {
        keep = [];
        for (final DemuxedPacket p in cluster.packets) {
          if (started) {
            keep.add(p);
          } else if (p.timestamp <= start) {
            before = p;
          } else {
            started = true;
            if (before != null) keep.add(before);
            keep.add(p);
          }
        }
      }
      if (keep.isNotEmpty) yield await readPackets(_reader, keep);
    }
    if (!started && before != null) {
      yield await readPackets(_reader, [before]);
    }
  }

  /// The audio packets of the cluster at [h], and where the cluster ends.
  Future<({List<DemuxedPacket> packets, int end})> _cluster(
    _Buffered reader,
    _Header h,
  ) async {
    final List<DemuxedPacket> packets = [];
    int clusterTime = 0;
    final int? end = h.size == null ? null : h.data + h.size!;
    int at = h.data;
    while (end == null ? at < _reader.length : at < end) {
      final _Header? c = await reader.header(at);
      if (c == null) break;
      if (end == null && _topLevel.contains(c.id)) {
        return (packets: packets, end: at);
      }
      if (c.size == null) break;
      if (c.id == _clusterTimecode) {
        clusterTime = await reader.uint(c);
      } else if (c.id == _simpleBlock) {
        await _block(reader, c.data, c.size!, clusterTime, packets);
      } else if (c.id == _blockGroup) {
        _Header? block;
        int discard = 0;
        await reader.forChildren(c.data, c.size!, (b) async {
          if (b.id == _blockId) block = b;
          if (b.id == _discardPadding) {
            // A signed number of nanoseconds.
            final int value = await reader.uint(b);
            final int bits = 8 * b.size!;
            discard = value >= 1 << (bits - 1) ? value - (1 << bits) : value;
          }
          return true;
        });
        final _Header? found = block;
        if (found != null) {
          final int before = packets.length;
          await _block(reader, found.data, found.size!, clusterTime, packets);
          if (discard > 0 && packets.length > before) {
            // The samples to drop at the end of the block's last frame: the
            // codec's padding after the media's end.
            final DemuxedPacket last = packets.removeLast();
            packets.add(
              DemuxedPacket(
                offset: last.offset,
                size: last.size,
                timestamp: last.timestamp,
                duration: last.duration,
                discardEnd: Duration(microseconds: discard ~/ 1000),
              ),
            );
          }
        }
      }
      at = c.data + c.size!;
    }
    return (packets: packets, end: end ?? at);
  }

  Future<void> _block(
    _Buffered reader,
    int data,
    int size,
    int clusterTime,
    List<DemuxedPacket> packets,
  ) async {
    final Uint8List head = await reader.read(data, size < 64 ? size : 64);
    final ({int value, int length}) number = _vint(head, 0, keepMarker: false);
    if (number.value != _trackNumber) return;
    int p = number.length;
    final int relative = ByteData.sublistView(head, p, p + 2).getInt16(0);
    final int flags = head[p + 2];
    p += 3;
    final Duration time =
        Duration(microseconds: (clusterTime + relative) * _scale ~/ 1000) -
        _codecDelayTime;
    final int lacing = (flags >> 1) & 3;
    if (lacing == 0) {
      packets.add(
        DemuxedPacket(offset: data + p, size: size - p, timestamp: time),
      );
      return;
    }
    // Laced frames share the block's time; the decoder's output places them
    // one after the other.
    final Uint8List all = await reader.read(data, size);
    final int count = all[p] + 1;
    p++;
    final List<int> sizes = [];
    if (lacing == 2) {
      for (int i = 0; i < count - 1; i++) {
        int frame = 0;
        int byte;
        do {
          byte = all[p++];
          frame += byte;
        } while (byte == 255);
        sizes.add(frame);
      }
    } else if (lacing == 3) {
      final ({int value, int length}) first = _vint(all, p, keepMarker: false);
      p += first.length;
      sizes.add(first.value);
      for (int i = 1; i < count - 1; i++) {
        final ({int value, int length}) delta = _vint(
          all,
          p,
          keepMarker: false,
        );
        p += delta.length;
        final int bias = (1 << (7 * delta.length - 1)) - 1;
        sizes.add(sizes.last + delta.value - bias);
      }
    } else {
      final int each = (size - p) ~/ count;
      for (int i = 0; i < count - 1; i++) {
        sizes.add(each);
      }
    }
    sizes.add(size - p - sizes.fold<int>(0, (a, b) => a + b));
    int offset = data + p;
    for (final int frame in sizes) {
      packets.add(DemuxedPacket(offset: offset, size: frame, timestamp: time));
      offset += frame;
    }
  }
}

/// A variable-length integer of EBML at [at]: its value (with the length
/// marker kept for ids) and its length in bytes.
({int value, int length}) _vint(
  Uint8List b,
  int at, {
  required bool keepMarker,
}) {
  final int first = b[at];
  int length = 1;
  while (length <= 8 && first & (0x80 >> (length - 1)) == 0) {
    length++;
  }
  if (length > 8) {
    throw const MediaUnsupported('The file has a broken EBML number.');
  }
  int value = keepMarker ? first : first & ((0x80 >> (length - 1)) - 1);
  for (int i = 1; i < length; i++) {
    value = (value << 8) | b[at + i];
  }
  return (value: value, length: length);
}

/// A [MediaByteReader] read through a window, so that the many small reads
/// of element headers cost one read of the source each window.
final class _Buffered {
  _Buffered(this._source);

  final MediaByteReader _source;
  Uint8List _window = Uint8List(0);
  int _windowStart = 0;

  static const int _size = 256 * 1024;

  Future<Uint8List> read(int offset, int count) async {
    final int end = offset + count;
    if (offset < _windowStart || end > _windowStart + _window.length) {
      if (count > _size) return _source.read(offset, count);
      _window = await _source.read(offset, _size);
      _windowStart = offset;
    }
    final int from = offset - _windowStart;
    final int to = end - _windowStart > _window.length
        ? _window.length
        : end - _windowStart;
    return Uint8List.sublistView(_window, from, to);
  }

  /// The element header at [at]; null at the end of the file.
  Future<_Header?> header(int at) async {
    if (at >= _source.length) return null;
    final Uint8List b = await read(at, 12);
    if (b.isEmpty) return null;
    final ({int value, int length}) id = _vint(b, 0, keepMarker: true);
    final ({int value, int length}) size = _vint(
      b,
      id.length,
      keepMarker: false,
    );
    final bool unknown = size.value == (1 << (7 * size.length)) - 1;
    return (
      id: id.value,
      size: unknown ? null : size.value,
      data: at + id.length + size.length,
    );
  }

  /// Calls [each] for every child of the content [data].. [data] + [size],
  /// until it answers false.
  Future<void> forChildren(
    int data,
    int size,
    Future<bool> Function(_Header child) each,
  ) async {
    int at = data;
    final int end = data + size;
    while (at < end) {
      final _Header? h = await header(at);
      if (h == null || h.size == null) return;
      if (!await each(h)) return;
      at = h.data + h.size!;
    }
  }

  Future<int> uint(_Header h) async {
    final Uint8List b = await read(h.data, h.size!);
    int value = 0;
    for (final int byte in b) {
      value = (value << 8) | byte;
    }
    return value;
  }

  Future<double> float(_Header h) async {
    final Uint8List b = await read(h.data, h.size!);
    final ByteData d = ByteData.sublistView(b);
    return h.size == 4 ? d.getFloat32(0) : d.getFloat64(0);
  }
}
