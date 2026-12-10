/// The demuxers of the browser's long-media path, run on the fixtures.
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_media_extract_platform/src/demux/demuxer.dart';
import 'package:tom_media_extract_platform/src/demux/mp4_demuxer.dart';
import 'package:tom_media_extract_platform/src/demux/webm_demuxer.dart';
import 'package:tom_media_model/tom_media_model.dart';

MemoryMediaByteReader fixture(String name) => MemoryMediaByteReader(
  File('../tom_media_demo_kit/assets/extract/$name').readAsBytesSync(),
);

Future<List<PacketData>> all(AudioDemuxer demuxer, [Duration? start]) async => [
  await for (final List<PacketData> batch in demuxer.packets(
    start: start ?? Duration.zero,
  ))
    ...batch,
];

void main() {
  for (final String name in ['h264_aac.mp4', 'hevc_aac.mov']) {
    test('$name: the AAC track, its packets and the edit list', () async {
      final AudioDemuxer demuxer = (await openAudioDemuxer(fixture(name)))!;
      expect(demuxer, isA<Mp4AudioDemuxer>());
      expect(demuxer.container, name.endsWith('mov') ? 'mov' : 'mp4');
      expect(demuxer.track.codec, 'mp4a.40.2');
      expect([demuxer.track.sampleRate, demuxer.track.channels], [44100, 2]);
      // AudioSpecificConfig of AAC-LC, 44.1 kHz, stereo (ffmpeg adds the
      // SBR signalling extension after it).
      expect(demuxer.track.description!.sublist(0, 2), [0x12, 0x10]);
      expect(demuxer.duration!.inMilliseconds, closeTo(10000, 30));
      // The edit list starts the media after AAC's 1024 priming samples,
      // and ends it at 10 s, before the last packet's padding.
      expect(demuxer.leadIn.inMicroseconds, 1024 * 1000000 ~/ 44100);
      expect(await demuxer.mediaEnd(), const Duration(seconds: 10));
      final List<PacketData> packets = await all(demuxer);
      // 1024 samples a packet: 10 s at 44.1 kHz and the priming packet.
      expect(packets.length, inInclusiveRange(431, 433));
      // From 0 the priming packet comes first, before the media starts.
      expect(
        packets.first.packet.timestamp.inMicroseconds,
        -(1024 * 1000000 ~/ 44100),
      );
      expect(packets.first.data.length, packets.first.packet.size);
      // An AAC raw packet never starts like an ADTS header.
      expect(
        packets[5].data[0] == 0xFF && packets[5].data[1] & 0xF0 == 0xF0,
        isFalse,
      );
      for (int i = 1; i < packets.length; i++) {
        expect(
          packets[i].packet.timestamp,
          greaterThan(packets[i - 1].packet.timestamp),
        );
      }
      final List<PacketData> from = await all(
        demuxer,
        const Duration(seconds: 6),
      );
      // One packet before the one that plays at 6 s.
      expect(
        from[1].packet.timestamp,
        lessThanOrEqualTo(const Duration(seconds: 6)),
      );
      expect(from[2].packet.timestamp, greaterThan(const Duration(seconds: 6)));
    });
  }

  test(
    'vp9_opus.webm: the Opus track with its header, sought by cues',
    () async {
      final AudioDemuxer demuxer = (await openAudioDemuxer(
        fixture('vp9_opus.webm'),
      ))!;
      expect(demuxer, isA<WebmAudioDemuxer>());
      expect(demuxer.container, 'webm');
      expect(demuxer.track.codec, 'opus');
      expect([demuxer.track.sampleRate, demuxer.track.channels], [48000, 2]);
      expect(
        String.fromCharCodes(demuxer.track.description!.sublist(0, 8)),
        'OpusHead',
      );
      expect(demuxer.duration!.inMilliseconds, closeTo(10008, 30));
      final List<PacketData> packets = await all(demuxer);
      // 20 ms a packet.
      expect(packets.length, inInclusiveRange(499, 502));
      expect(
        packets.first.packet.timestamp.inMilliseconds,
        inInclusiveRange(-7, 0),
      );
      final List<PacketData> from = await all(
        demuxer,
        const Duration(seconds: 6),
      );
      expect(
        from.first.packet.timestamp,
        lessThanOrEqualTo(const Duration(seconds: 6)),
      );
      expect(
        from.first.packet.timestamp,
        greaterThan(const Duration(milliseconds: 5960)),
      );
      expect(from.length, inInclusiveRange(199, 202));
      // The codec's padding after the media's end is marked on the last
      // packet: the media ends at 10 s, the pre-skip and the padding off.
      final DemuxedPacket last = packets.last.packet;
      expect(packets.where((p) => p.packet.discardEnd != null), hasLength(1));
      expect(
        (last.timestamp + const Duration(milliseconds: 20) - last.discardEnd!)
            .inMicroseconds,
        closeTo(10000000, 1000),
      );
      expect(demuxer.leadIn, const Duration(microseconds: 6500));
      // The last block's millisecond time is put on Opus's packet grid.
      expect(await demuxer.mediaEnd(), const Duration(seconds: 10));
    },
  );

  test('h264_aac.mkv: the AAC track of a Matroska file', () async {
    final AudioDemuxer demuxer = (await openAudioDemuxer(
      fixture('h264_aac.mkv'),
    ))!;
    expect(demuxer.container, 'matroska');
    expect(demuxer.track.codec, 'mp4a.40.2');
    expect(demuxer.track.description!.sublist(0, 2), [0x12, 0x10]);
    final List<PacketData> packets = await all(demuxer);
    expect(packets.length, inInclusiveRange(431, 434));
    expect(packets.first.packet.timestamp.inMilliseconds, -23);
    // CodecDelay: AAC's 1024 priming samples. The file marks no padding:
    // where the sound ends is not stated.
    expect(demuxer.leadIn.inMicroseconds, closeTo(23220, 1));
    expect(await demuxer.mediaEnd(), isNull);
  });

  test('a file without a known container gives null', () async {
    expect(
      await openAudioDemuxer(MemoryMediaByteReader(Uint8List(64))),
      isNull,
    );
  });

  test('recorded_macos.mp4: an empty edit before the sound, Apple\'s '
      'priming after it', () async {
    final AudioDemuxer demuxer = (await openAudioDemuxer(
      fixture('recorded_macos.mp4'),
    ))!;
    expect(demuxer.editCount, 2);
    expect(demuxer.delay.inMicroseconds, 3359 * 1000000 ~/ 44100);
    expect(demuxer.leadIn.inMicroseconds, (2112 - 3359) * 1000000 ~/ 44100);
    // The sound track's edit: 76 ms of nothing, then 132096 samples.
    expect(
      await demuxer.mediaEnd(),
      Duration(microseconds: 3359 * 1000000 ~/ 44100) +
          Duration(microseconds: 132096 * 1000000 ~/ 44100),
    );
  });

  test('h264_aac.mp4: one edit, no empty edit', () async {
    final AudioDemuxer demuxer = (await openAudioDemuxer(
      fixture('h264_aac.mp4'),
    ))!;
    expect(demuxer.editCount, 1);
    expect(demuxer.delay, Duration.zero);
  });
}
