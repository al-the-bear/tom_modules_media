/// Finding the encoded sound in a container, for a decoder that takes it
/// packet by packet (the browser's WebCodecs).
library;

import 'dart:typed_data';

import 'package:tom_media_model/tom_media_model.dart';

import 'mp4_demuxer.dart';
import 'webm_demuxer.dart';

/// The sound track a demuxer found, as WebCodecs' `AudioDecoder` is
/// configured with it.
final class DemuxedAudioTrack {
  const DemuxedAudioTrack({
    required this.codec,
    required this.sampleRate,
    required this.channels,
    this.description,
  });

  /// The codec string: `mp4a.40.2` for AAC-LC, `opus`, `vorbis`, `flac`,
  /// `mp3`; for another codec the name the file gives it (`samr`,
  /// `A_PCM/INT/LIT`), which a decoder does not take.
  final String codec;

  final int sampleRate;
  final int channels;

  /// The decoder's configuration: AAC's AudioSpecificConfig, Opus's
  /// identification header, FLAC's stream information.
  final Uint8List? description;

  @override
  String toString() => '$codec $sampleRate Hz x$channels';
}

/// An encoded packet: where its bytes lie in the file, and when it plays.
final class DemuxedPacket {
  const DemuxedPacket({
    required this.offset,
    required this.size,
    required this.timestamp,
    this.duration,
    this.discardEnd,
  });

  final int offset;
  final int size;

  /// When its first sample plays, from the start of the media; negative for
  /// a codec's priming samples.
  final Duration timestamp;
  final Duration? duration;

  /// How much of its decoded end to drop: the codec's padding after the
  /// media's end (Matroska's DiscardPadding); null for none.
  final Duration? discardEnd;

  @override
  String toString() => 'packet @$timestamp, $size bytes at $offset';
}

/// A packet with its bytes.
typedef PacketData = ({DemuxedPacket packet, Uint8List data});

/// The encoded sound of a container, packet by packet.
abstract interface class AudioDemuxer {
  /// The container's name: `mp4`, `mov`, `webm`, `matroska`.
  String get container;

  DemuxedAudioTrack get track;

  /// What the container states; null when it states nothing (a browser's
  /// own recording).
  Duration? get duration;

  /// Where the sound ends, from the start of the media, where the container
  /// states it exactly: an MP4's or QuickTime file's edit (or the track's
  /// own duration), a Matroska file's padding marked on its last block (read
  /// from the last cue). Null where it does not. A decoder's output past it
  /// is the codec's padding.
  Future<Duration?> mediaEnd();

  /// How long the movie runs before the sound starts: an MP4's or QuickTime
  /// file's empty edits; zero elsewhere.
  Duration get delay;

  /// The entries of the sound track's edit list (an MP4's or QuickTime
  /// file's); 0 without one, and in WebM and Matroska.
  int get editCount;

  /// How long the decoded sound runs before the media starts: the codec's
  /// priming (AAC) or pre-skip (Opus), as an MP4's or QuickTime file's edit
  /// list or a Matroska track's CodecDelay states it; negative when an
  /// empty edit starts the sound later. Every packet's time already has it
  /// taken off.
  Duration get leadIn;

  /// The packets from at least one before the one that plays at or before
  /// [start] (a decoder's first packet comes out wrong), in order, in
  /// batches read with one read each.
  Stream<List<PacketData>> packets({Duration start = Duration.zero});
}

/// Opens the sound of the container in [reader]: MP4 and MOV, WebM and
/// Matroska. Null when the container is none of them; a [MediaUnsupported]
/// when it has no sound track.
Future<AudioDemuxer?> openAudioDemuxer(MediaByteReader reader) async {
  final Uint8List head = await reader.read(0, 12);
  if (head.length < 8) return null;
  if (head[0] == 0x1A &&
      head[1] == 0x45 &&
      head[2] == 0xDF &&
      head[3] == 0xA3) {
    return WebmAudioDemuxer.open(reader);
  }
  final String type = String.fromCharCodes(head.sublist(4, 8));
  if (type == 'ftyp' ||
      type == 'moov' ||
      type == 'mdat' ||
      type == 'wide' ||
      type == 'free') {
    return Mp4AudioDemuxer.open(reader);
  }
  return null;
}

/// Reads [packets] in as few reads as the gaps between them allow: a run of
/// packets no more than [maxGap] apart and [maxSpan] long is one read.
Future<List<PacketData>> readPackets(
  MediaByteReader reader,
  List<DemuxedPacket> packets, {
  int maxGap = 64 * 1024,
  int maxSpan = 2 * 1024 * 1024,
}) async {
  final List<PacketData> out = [];
  int i = 0;
  while (i < packets.length) {
    final int start = packets[i].offset;
    int end = start + packets[i].size;
    int j = i + 1;
    while (j < packets.length) {
      final DemuxedPacket next = packets[j];
      final int nextEnd = next.offset + next.size;
      if (next.offset < start ||
          next.offset - end > maxGap ||
          nextEnd - start > maxSpan) {
        break;
      }
      if (nextEnd > end) end = nextEnd;
      j++;
    }
    final Uint8List span = await reader.read(start, end - start);
    for (int k = i; k < j; k++) {
      final DemuxedPacket packet = packets[k];
      final int from = packet.offset - start;
      if (from + packet.size > span.length) {
        throw MediaUnsupported(
          'The file ends inside a packet.',
          detail: 'packet at ${packet.offset}, ${packet.size} bytes',
        );
      }
      out.add((
        packet: packet,
        data: Uint8List.sublistView(span, from, from + packet.size),
      ));
    }
    i = j;
  }
  return out;
}

/// The length of an Opus packet in frames at 48 kHz, from its TOC byte
/// (RFC 6716 § 3.1); null for an empty or malformed packet.
int? opusPacketFrames(Uint8List packet) {
  if (packet.isEmpty) return null;
  final int config = packet[0] >> 3;
  // Frame length per configuration, in frames at 48 kHz: SILK (0-11) 10,
  // 20, 40, 60 ms; hybrid (12-15) 10, 20 ms; CELT (16-31) 2.5, 5, 10, 20 ms.
  final int frame = config < 12
      ? const [480, 960, 1920, 2880][config & 3]
      : config < 16
      ? const [480, 960][config & 1]
      : const [120, 240, 480, 960][config & 3];
  final int count = switch (packet[0] & 3) {
    0 => 1,
    1 || 2 => 2,
    _ => packet.length > 1 ? packet[1] & 0x3f : 0,
  };
  return count == 0 ? null : frame * count;
}
