/// The WAV writing and the host for a file system.
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_media_capture_record/io.dart';

void main() {
  final Directory scratch = Directory('.dart_tool/test_scratch');

  setUp(() {
    if (scratch.existsSync()) scratch.deleteSync(recursive: true);
  });
  tearDown(() {
    if (scratch.existsSync()) scratch.deleteSync(recursive: true);
  });

  test('a WAV header reads back as what it was written for', () async {
    const PcmFormat format = PcmFormat(sampleRate: 22050, channels: 2);
    final Uint8List file = Uint8List.fromList([
      ...wavHeader(format, 22050 * 4),
      ...Uint8List(22050 * 4),
    ]);
    final facts = (await readMediaHeader(MemoryMediaByteReader(file)))!;
    expect([facts.sampleRate, facts.channels], [22050, 2]);
    expect(facts.duration, const Duration(seconds: 1));
  });

  test('the framer keeps a split frame for the next piece', () {
    final Pcm16Framer framer = Pcm16Framer(
      const PcmFormat(sampleRate: 1000, channels: 2),
    );
    expect(framer.add(Uint8List(3)), isNull);
    final AudioChunk chunk = framer.add(Uint8List(5))!;
    expect(chunk.frames, 2);
    expect(framer.frames, 2);
    expect(framer.add(Uint8List(4))!.start, const Duration(milliseconds: 2));
  });

  test('the peak of silence is the floor, of full scale 0 dBFS', () {
    expect(
      peakDbfs(AudioChunk(format: PcmFormat.speech, samples: Float32List(8))),
      AudioLevel.floorDbfs,
    );
    expect(
      peakDbfs(
        AudioChunk(
          format: PcmFormat.speech,
          samples: Float32List.fromList([0.1, -1]),
        ),
      ),
      0,
    );
  });

  test('a memory WAV is a source of bytes and can be thrown away', () async {
    final MemoryWavSink sink = MemoryWavSink(name: 'take.wav')
      ..add(Uint8List(32));
    expect(sink.length, 32);
    final MediaBytesSource source =
        await sink.close(PcmFormat.speech) as MediaBytesSource;
    expect(source.bytes.length, 76);
    expect(source.name, 'take.wav');
    expect(() => sink.add(Uint8List(2)), throwsStateError);
    final MemoryWavSink other = MemoryWavSink()..add(Uint8List(4));
    await other.discard();
    expect(other.length, 0);
  });

  test('a file WAV is written as the sound arrives and read back', () async {
    final IoRecordHost host = IoRecordHost(folder: scratch.path);
    final String path = (await host.newRecordingPath(AudioFileFormat.wav))!;
    expect(path, endsWith('.wav'));
    expect(path, isNot(await host.newRecordingPath(AudioFileFormat.wav)));
    final WavSink sink = await host.openWav(path);
    sink
      ..add(Uint8List(16000))
      ..add(Uint8List(16000));
    expect(await sink.close(PcmFormat.speech), MediaSource.file(path));
    final MediaByteReader reader = (await host.reader(path))!;
    expect(reader.length, 32044);
    final facts = (await readMediaHeader(reader))!;
    expect(facts.duration, const Duration(seconds: 1));
    expect(await reader.read(32040, 100), hasLength(4));
    await host.delete(path);
    expect(await host.reader(path), isNull);
    await host.delete(path);
  });

  test('a discarded file WAV is deleted', () async {
    final IoRecordHost host = IoRecordHost(folder: scratch.path);
    final String path = (await host.newRecordingPath(AudioFileFormat.wav))!;
    final WavSink sink = await host.openWav(path);
    sink.add(Uint8List(10));
    await sink.discard();
    expect(File(path).existsSync(), isFalse);
    expect(await host.openWav(null), isA<MemoryWavSink>());
  });

  test(
    'on Linux the programs record needs are looked for on the PATH',
    () async {
      final Directory bin = Directory('${scratch.path}/bin')
        ..createSync(recursive: true);
      File('${bin.path}/parecord').writeAsStringSync('');
      final IoRecordHost host = IoRecordHost(
        folder: scratch.path,
        environment: {'PATH': '/nowhere:${bin.path}'},
      );
      expect(await host.missingPrograms(RecorderPlatform.linux), [
        'pactl',
        'ffmpeg',
      ]);
      expect(await host.missingPrograms(RecorderPlatform.macos), isEmpty);
      expect(host.isOnPath('parecord'), isTrue);
    },
  );
}
