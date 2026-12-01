/// The sound of an MP4 or MOV file, packet by packet.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:tom_media_model/tom_media_model.dart';

import 'demuxer.dart';

/// Reads the sound track's sample table out of an MP4 or MOV file's movie
/// box (wherever it lies) and hands out its packets: AAC, Opus, FLAC or
/// MP3, the edit list's start applied.
final class Mp4AudioDemuxer implements AudioDemuxer {
  Mp4AudioDemuxer._(
    this._reader,
    this.container,
    this.track,
    this.duration,
    this.leadIn,
    this.delay,
    this.editCount,
    this._end,
    this._packets,
  );

  /// Reads the movie box of [reader] and its sound track.
  static Future<Mp4AudioDemuxer> open(MediaByteReader reader) async {
    final ({Uint8List moov, String brand}) found = await _findMoov(reader);
    final _Box root = _Box(found.moov, 0, found.moov.length);
    int movieScale = 1000;
    Duration? duration;
    final _Box? mvhd = root.child('mvhd');
    if (mvhd != null) {
      final ByteData d = mvhd.data;
      final int version = d.getUint8(0);
      movieScale = version == 1 ? d.getUint32(20) : d.getUint32(12);
      final int length = version == 1 ? _u64(d, 24) : d.getUint32(16);
      if (movieScale > 0) {
        duration = Duration(microseconds: length * 1000000 ~/ movieScale);
      }
    }
    for (final _Box trak in root.children('trak')) {
      final _Box? mdia = trak.child('mdia');
      final _Box? hdlr = mdia?.child('hdlr');
      if (hdlr == null || hdlr.fourCC(8) != 'soun') continue;
      return _openTrack(reader, found.brand, trak, mdia!, movieScale, duration);
    }
    throw const MediaUnsupported('The file has no sound track.');
  }

  final MediaByteReader _reader;

  @override
  final String container;

  @override
  final DemuxedAudioTrack track;

  @override
  final Duration? duration;

  @override
  final Duration leadIn;

  @override
  final Duration delay;

  @override
  final int editCount;

  final Duration _end;

  @override
  Future<Duration?> mediaEnd() async => _end;

  final List<DemuxedPacket> _packets;

  /// Every packet of the sound track, in order.
  List<DemuxedPacket> get allPackets => List.unmodifiable(_packets);

  @override
  Stream<List<PacketData>> packets({Duration start = Duration.zero}) async* {
    // The last packet that starts at or before [start].
    int low = 0;
    int high = _packets.length - 1;
    int first = 0;
    while (low <= high) {
      final int middle = (low + high) >> 1;
      if (_packets[middle].timestamp <= start) {
        first = middle;
        low = middle + 1;
      } else {
        high = middle - 1;
      }
    }
    // One packet more: an AAC frame decodes from its own packet and the one
    // before (the transform overlaps), so the first packet a decoder gets
    // comes out wrong. Before the media's first packet that is the priming
    // packet, which the edit list puts before 0.
    if (first > 0) first--;
    const int batch = 256;
    for (int i = first; i < _packets.length; i += batch) {
      final int end = i + batch < _packets.length ? i + batch : _packets.length;
      yield await readPackets(_reader, _packets.sublist(i, end));
    }
  }

  static Future<({Uint8List moov, String brand})> _findMoov(
    MediaByteReader reader,
  ) async {
    int offset = 0;
    String brand = 'mp4';
    while (offset + 8 <= reader.length) {
      final Uint8List h = await reader.read(offset, 16);
      if (h.length < 8) break;
      final ByteData d = ByteData.sublistView(h);
      int size = d.getUint32(0);
      int header = 8;
      if (size == 1 && h.length >= 16) {
        size = _u64(d, 8);
        header = 16;
      } else if (size == 0) {
        size = reader.length - offset;
      }
      if (size < header) break;
      final String type = latin1.decode(h.sublist(4, 8));
      if (type == 'ftyp') {
        final Uint8List f = await reader.read(offset + header, 4);
        if (latin1.decode(f) == 'qt  ') brand = 'mov';
      }
      if (type == 'moov') {
        return (
          moov: await reader.read(offset + header, size - header),
          brand: brand,
        );
      }
      offset += size;
    }
    throw const MediaUnsupported('The MP4 file has no movie box.');
  }

  static Mp4AudioDemuxer _openTrack(
    MediaByteReader reader,
    String brand,
    _Box trak,
    _Box mdia,
    int movieScale,
    Duration? duration,
  ) {
    final ByteData mdhd = mdia.child('mdhd')!.data;
    final int scale = mdhd.getUint8(0) == 1
        ? mdhd.getUint32(20)
        : mdhd.getUint32(12);
    final _Box stbl = mdia.child('minf')!.child('stbl')!;
    final DemuxedAudioTrack track = _describe(stbl.child('stsd')!);

    // The edit list: empty edits shift the media later, the first real
    // edit's media time is where the media's own clock starts playing.
    int shift = 0;
    int mediaStart = 0;
    // The real edit's length in the movie's time scale; null without one.
    int? editLength;
    int editCount = 0;
    final _Box? elst = trak.child('edts')?.child('elst');
    if (elst != null) {
      final ByteData d = elst.data;
      final int version = d.getUint8(0);
      final int count = d.getUint32(4);
      editCount = count;
      int at = 8;
      for (int i = 0; i < count; i++) {
        final int segment = version == 1 ? _u64(d, at) : d.getUint32(at);
        final int mediaTime = version == 1
            ? _s64(d, at + 8)
            : d.getInt32(at + 4);
        at += version == 1 ? 20 : 12;
        if (mediaTime == -1) {
          shift += segment * scale ~/ movieScale;
        } else {
          mediaStart = mediaTime;
          editLength = segment;
          break;
        }
      }
    }

    final List<int> sizes = _sizes(stbl.child('stsz')!.data);
    final List<int> chunkOffsets = stbl.child('stco') != null
        ? _offsets32(stbl.child('stco')!.data)
        : _offsets64(stbl.child('co64')!.data);
    final ByteData stsc = stbl.child('stsc')!.data;
    final ByteData stts = stbl.child('stts')!.data;

    final List<DemuxedPacket> packets = [];
    // Samples per chunk from the sample-to-chunk table.
    final int stscCount = stsc.getUint32(4);
    int sample = 0;
    int ttsEntry = 0;
    int ttsLeft = stts.getUint32(4) > 0 ? stts.getUint32(8) : 0;
    int ttsDelta = stts.getUint32(4) > 0 ? stts.getUint32(12) : 0;
    int dts = 0;
    for (int c = 0; c < chunkOffsets.length; c++) {
      int perChunk = 0;
      for (int e = 0; e < stscCount; e++) {
        final int firstChunk = stsc.getUint32(8 + e * 12) - 1;
        if (firstChunk > c) break;
        perChunk = stsc.getUint32(8 + e * 12 + 4);
      }
      int offset = chunkOffsets[c];
      for (int s = 0; s < perChunk && sample < sizes.length; s++) {
        while (ttsLeft == 0 && ttsEntry + 1 < stts.getUint32(4)) {
          ttsEntry++;
          ttsLeft = stts.getUint32(8 + ttsEntry * 8);
          ttsDelta = stts.getUint32(8 + ttsEntry * 8 + 4);
        }
        final int time = dts - mediaStart + shift;
        packets.add(
          DemuxedPacket(
            offset: offset,
            size: sizes[sample],
            timestamp: Duration(microseconds: time * 1000000 ~/ scale),
            duration: Duration(microseconds: ttsDelta * 1000000 ~/ scale),
          ),
        );
        offset += sizes[sample];
        dts += ttsDelta;
        if (ttsLeft > 0) ttsLeft--;
        sample++;
      }
    }
    // Without an edit the track's own duration says where it ends.
    final int trackLength = mdhd.getUint8(0) == 1
        ? _u64(mdhd, 24)
        : mdhd.getUint32(16);
    final Duration end =
        Duration(microseconds: shift * 1000000 ~/ scale) +
        (editLength != null && editLength > 0
            ? Duration(microseconds: editLength * 1000000 ~/ movieScale)
            : Duration(
                microseconds: (trackLength - mediaStart) * 1000000 ~/ scale,
              ));
    return Mp4AudioDemuxer._(
      reader,
      brand,
      track,
      duration,
      Duration(microseconds: (mediaStart - shift) * 1000000 ~/ scale),
      Duration(microseconds: shift * 1000000 ~/ scale),
      editCount,
      end,
      packets,
    );
  }

  static DemuxedAudioTrack _describe(_Box stsd) {
    // Version and flags, the entry count, then the first entry.
    final ByteData d = stsd.data;
    final int entrySize = d.getUint32(8);
    final String format = latin1.decode(
      stsd.bytes.sublist(stsd.start + 12, stsd.start + 16),
    );
    final int body = stsd.start + 16;
    final _Box entry = _Box(stsd.bytes, body, stsd.start + 8 + entrySize);
    final ByteData e = entry.data;
    final int version = e.getUint16(8);
    int channels = e.getUint16(16);
    int rate = e.getUint32(24) >> 16;
    int children = 28;
    if (version == 1) children = 44;
    if (version == 2) {
      children = 64;
      rate = e.getFloat64(32).round();
      channels = e.getUint32(40);
    }
    final _Box boxes = _Box(stsd.bytes, body + children, entry.end);
    switch (format) {
      case 'mp4a':
        final _Box? esds = boxes.find('esds');
        if (esds == null) {
          throw const MediaUnsupported(
            'The AAC track has no decoder configuration.',
          );
        }
        final ({int objectType, Uint8List? config}) es = _esds(esds);
        if (es.objectType == 0x6B || es.objectType == 0x69) {
          return DemuxedAudioTrack(
            codec: 'mp3',
            sampleRate: rate,
            channels: channels,
          );
        }
        final Uint8List? config = es.config;
        if (config == null || config.isEmpty) {
          throw const MediaUnsupported(
            'The AAC track has no AudioSpecificConfig.',
          );
        }
        int audioObjectType = config[0] >> 3;
        if (audioObjectType == 31 && config.length > 1) {
          audioObjectType = 32 + (((config[0] & 7) << 3) | (config[1] >> 5));
        }
        return DemuxedAudioTrack(
          codec: 'mp4a.40.$audioObjectType',
          sampleRate: rate,
          channels: channels,
          description: config,
        );
      case 'Opus':
        final _Box? dOps = boxes.find('dOps');
        return DemuxedAudioTrack(
          codec: 'opus',
          sampleRate: 48000,
          channels: channels,
          description: dOps == null ? null : _opusHead(dOps),
        );
      case 'fLaC':
        final _Box? dfLa = boxes.find('dfLa');
        return DemuxedAudioTrack(
          codec: 'flac',
          sampleRate: rate,
          channels: channels,
          description: dfLa == null
              ? null
              : Uint8List.fromList([
                  ...latin1.encode('fLaC'),
                  ...dfLa.bytes.sublist(dfLa.start + 4, dfLa.end),
                ]),
        );
      case '.mp3':
        return DemuxedAudioTrack(
          codec: 'mp3',
          sampleRate: rate,
          channels: channels,
        );
      default:
        // Named as the file names it; a decoder that does not know the name
        // says so when asked.
        return DemuxedAudioTrack(
          codec: format,
          sampleRate: rate,
          channels: channels,
        );
    }
  }

  static ({int objectType, Uint8List? config}) _esds(_Box esds) {
    final Uint8List b = esds.bytes;
    int at = esds.start + 4;
    int objectType = 0;
    Uint8List? config;
    (int, int) length(int from) {
      int value = 0;
      int i = from;
      for (int n = 0; n < 4; n++) {
        final int byte = b[i++];
        value = (value << 7) | (byte & 0x7F);
        if (byte & 0x80 == 0) break;
      }
      return (value, i);
    }

    while (at < esds.end) {
      final int tag = b[at];
      final (int size, int body) = length(at + 1);
      switch (tag) {
        case 0x03:
          int p = body + 3;
          final int flags = b[body + 2];
          if (flags & 0x80 != 0) p += 2;
          if (flags & 0x40 != 0) p += 1 + b[p];
          if (flags & 0x20 != 0) p += 2;
          at = p;
          continue;
        case 0x04:
          objectType = b[body];
          at = body + 13;
          continue;
        case 0x05:
          config = Uint8List.fromList(b.sublist(body, body + size));
          return (objectType: objectType, config: config);
        default:
          at = body + size;
      }
    }
    return (objectType: objectType, config: config);
  }

  /// An `OpusHead` from an MP4 `dOps` box: the same fields, little-endian.
  static Uint8List _opusHead(_Box dOps) {
    final ByteData d = dOps.data;
    final int channels = d.getUint8(1);
    final ByteData head = ByteData(19);
    final Uint8List magic = latin1.encode('OpusHead');
    for (int i = 0; i < 8; i++) {
      head.setUint8(i, magic[i]);
    }
    head.setUint8(8, 1);
    head.setUint8(9, channels);
    head.setUint16(10, d.getUint16(2), Endian.little);
    head.setUint32(12, d.getUint32(4), Endian.little);
    head.setInt16(16, d.getInt16(8), Endian.little);
    head.setUint8(18, d.getUint8(10));
    final List<int> mapping = d.getUint8(10) == 0
        ? const []
        : dOps.bytes.sublist(dOps.start + 11, dOps.end);
    return Uint8List.fromList([...head.buffer.asUint8List(), ...mapping]);
  }

  static List<int> _sizes(ByteData d) {
    final int fixed = d.getUint32(4);
    final int count = d.getUint32(8);
    if (fixed != 0) return List.filled(count, fixed);
    return [for (int i = 0; i < count; i++) d.getUint32(12 + i * 4)];
  }

  static List<int> _offsets32(ByteData d) => [
    for (int i = 0; i < d.getUint32(4); i++) d.getUint32(8 + i * 4),
  ];

  static List<int> _offsets64(ByteData d) => [
    for (int i = 0; i < d.getUint32(4); i++) _u64(d, 8 + i * 8),
  ];
}

int _u64(ByteData d, int at) =>
    d.getUint32(at) * 0x100000000 + d.getUint32(at + 4);

int _s64(ByteData d, int at) {
  final int high = d.getInt32(at);
  return high * 0x100000000 + d.getUint32(at + 4);
}

/// The body of a box (or of the whole movie box), whose children are
/// boxes.
final class _Box {
  _Box(this.bytes, this.start, this.end);

  final Uint8List bytes;
  final int start;
  final int end;

  ByteData get data => ByteData.sublistView(bytes, start, end);

  String fourCC(int at) =>
      latin1.decode(bytes.sublist(start + at, start + at + 4));

  /// The direct children named [type].
  Iterable<_Box> children(String type) sync* {
    int o = start;
    while (o + 8 <= end) {
      final ByteData d = ByteData.sublistView(bytes, o, o + 8);
      int size = d.getUint32(0);
      int header = 8;
      if (size == 1) {
        size = _u64(ByteData.sublistView(bytes, o + 8, o + 16), 0);
        header = 16;
      } else if (size == 0) {
        size = end - o;
      }
      if (size < header || o + size > end) return;
      if (latin1.decode(bytes.sublist(o + 4, o + 8)) == type) {
        yield _Box(bytes, o + header, o + size);
      }
      o += size;
    }
  }

  _Box? child(String type) {
    for (final _Box box in children(type)) {
      return box;
    }
    return null;
  }

  /// The first box named [type] among the children, or inside a `wave`
  /// child (QuickTime puts the decoder configuration there).
  _Box? find(String type) {
    final _Box? direct = child(type);
    if (direct != null) return direct;
    final _Box? wave = child('wave');
    return wave?.find(type);
  }
}
