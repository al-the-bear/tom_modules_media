/// Reading what a media file's header says.
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:tom_media_model/io.dart';

Future<MediaHeaderFacts?> read(String name) => readMediaHeader(
  MemoryMediaByteReader(File('test/fixtures/$name').readAsBytesSync()),
);

Matcher about(double seconds) => isA<Duration>().having(
  (d) => d.inMicroseconds / Duration.microsecondsPerSecond,
  'seconds',
  closeTo(seconds, 0.03),
);

void main() {
  test('an M4A file with its movie box after the data', () async {
    final facts = (await read('tone_aac_mono.m4a'))!;
    expect(facts.container, MediaContainer.mp4);
    expect(facts.mimeType, 'audio/mp4');
    expect(facts.audioCodec, 'aac');
    expect(facts.sampleRate, 44100);
    expect(facts.channels, 1);
    expect(facts.hasVideo, isFalse);
    expect(facts.duration, about(1.5));
  });

  test('an MP4 file with a picture and sound', () async {
    final facts = (await read('picture_320x240.mp4'))!;
    expect(facts.mimeType, 'video/mp4');
    expect(facts.videoCodec, 'avc1');
    expect([facts.width, facts.height], [320, 240]);
    expect(facts.audioCodec, 'aac');
    expect(facts.channels, 1);
    expect(facts.duration, about(1.0));
  });

  test('a WAV file', () async {
    final facts = (await read('tone_16k_stereo.wav'))!;
    expect(facts.container, MediaContainer.wav);
    expect(facts.mimeType, 'audio/wav');
    expect(facts.audioCodec, 'pcm');
    expect([facts.sampleRate, facts.channels], [16000, 2]);
    expect(facts.duration, about(1.0));
  });

  test('a WAV file whose writer never wrote the data length', () async {
    final Uint8List bytes = File(
      'test/fixtures/tone_16k_stereo.wav',
    ).readAsBytesSync();
    int data = 12;
    while (String.fromCharCodes(bytes.sublist(data, data + 4)) != 'data') {
      data +=
          8 + ByteData.sublistView(bytes, data + 4).getUint32(0, Endian.little);
    }
    ByteData.sublistView(bytes).setUint32(data + 4, 0, Endian.little);
    final facts = (await readMediaHeader(MemoryMediaByteReader(bytes)))!;
    expect(facts.duration, about(1.0));
  });

  test('a FLAC file', () async {
    final facts = (await read('tone_mono.flac'))!;
    expect(facts.container, MediaContainer.flac);
    expect(
      [facts.audioCodec, facts.sampleRate, facts.channels],
      ['flac', 48000, 1],
    );
    expect(facts.duration, about(2.0));
  });

  test('an Ogg Opus file', () async {
    final facts = (await read('tone_stereo.opus'))!;
    expect(facts.container, MediaContainer.ogg);
    expect(
      [facts.audioCodec, facts.sampleRate, facts.channels],
      ['opus', 48000, 2],
    );
    expect(facts.duration, about(1.0));
  });

  test('a WebM file is named, its details left out', () async {
    final facts = (await read('picture.webm'))!;
    expect(facts.container, MediaContainer.webm);
    expect(facts.duration, isNull);
    expect(facts.mimeType, 'audio/webm');
  });

  test('unknown or cut-short bytes give null', () async {
    expect(await readMediaHeader(MemoryMediaByteReader(Uint8List(3))), isNull);
    expect(
      await readMediaHeader(
        MemoryMediaByteReader(Uint8List.fromList(List.filled(100, 7))),
      ),
      isNull,
    );
    final Uint8List m4a = File(
      'test/fixtures/tone_aac_mono.m4a',
    ).readAsBytesSync();
    expect(
      await readMediaHeader(MemoryMediaByteReader(m4a.sublist(0, 200))),
      isNull,
    );
  });

  test('a memory reader gives fewer bytes at the end', () async {
    final reader = MemoryMediaByteReader(Uint8List.fromList([1, 2, 3]));
    expect(await reader.read(1, 10), [2, 3]);
    expect(await reader.read(5, 1), isEmpty);
    expect(reader.length, 3);
  });

  test('a file is read piece by piece from disk', () async {
    final reader = FileMediaByteReader.open('test/fixtures/tone_mono.flac')!;
    expect(reader.length, File('test/fixtures/tone_mono.flac').lengthSync());
    expect((await readMediaHeader(reader))!.container, MediaContainer.flac);
    expect(await reader.read(reader.length - 2, 10), hasLength(2));
    expect(await reader.read(reader.length, 10), isEmpty);
    expect(FileMediaByteReader.open('test/fixtures/none.wav'), isNull);
  });
}
