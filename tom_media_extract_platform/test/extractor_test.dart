/// The extractor over a scripted platform.
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_media_extract_platform/testing.dart';

const MediaSource video = MediaSource.file('/media/video.mp4');

Future<Float32List> samplesOf(Stream<AudioChunk> sound) async {
  final List<double> all = [];
  Duration? next;
  await for (final AudioChunk chunk in sound) {
    if (next != null) expect(chunk.start, next, reason: 'chunks follow');
    next = chunk.end;
    all.addAll(chunk.samples);
  }
  return Float32List.fromList(all);
}

void main() {
  group('sound', () {
    for (final bool converts in [false, true]) {
      test(
        'the whole sound in the format asked '
        '(${converts ? 'the platform converts the rate' : 'ours'})',
        () async {
          final FakeExtractBackend backend = FakeExtractBackend(
            convertsRate: converts,
          );
          final PlatformMediaExtractor extractor = PlatformMediaExtractor(
            backend: backend,
          );
          final List<MediaProgress> progress = [];
          final Float32List samples = await samplesOf(
            extractor.audio(video, onProgress: progress.add),
          );
          expect(samples.length, closeTo(160000, 2));
          expect(progress.last.fraction, closeTo(1, 0.001));
          expect(backend.open, isEmpty);
        },
      );
    }

    test('a range is exact to the sample, and neighbours fit', () async {
      final PlatformMediaExtractor extractor = PlatformMediaExtractor(
        backend: FakeExtractBackend(),
      );
      Future<Float32List> range(int fromMs, int ms) => samplesOf(
        extractor.audio(
          video,
          start: Duration(milliseconds: fromMs),
          duration: Duration(milliseconds: ms),
        ),
      );
      final Float32List whole = await range(3000, 2000);
      final Float32List a = await range(3000, 1250);
      final Float32List b = await range(4250, 750);
      expect(whole.length, 32000);
      expect(a.length, 20000);
      expect(b.length, 12000);
      for (int i = 0; i < whole.length; i++) {
        expect(i < a.length ? a[i] : b[i - a.length], closeTo(whole[i], 1e-6));
      }
    });

    test('the first chunk starts at the start asked', () async {
      final PlatformMediaExtractor extractor = PlatformMediaExtractor(
        backend: FakeExtractBackend(),
      );
      final AudioChunk first = await extractor
          .audio(video, start: const Duration(milliseconds: 2345))
          .first;
      expect(first.start, const Duration(milliseconds: 2345));
      expect(first.format, PcmFormat.speech);
    });

    test('a range past the end comes back short or empty', () async {
      final PlatformMediaExtractor extractor = PlatformMediaExtractor(
        backend: FakeExtractBackend(),
      );
      expect(
        (await samplesOf(
          extractor.audio(
            video,
            start: const Duration(seconds: 9),
            duration: const Duration(seconds: 5),
          ),
        )).length,
        closeTo(16000, 2),
      );
      expect(
        await samplesOf(
          extractor.audio(video, start: const Duration(seconds: 20)),
        ),
        isEmpty,
      );
    });

    test('cancelling stops the decoding and closes the reader', () async {
      final FakeExtractBackend backend = FakeExtractBackend();
      final PlatformMediaExtractor extractor = PlatformMediaExtractor(
        backend: backend,
      );
      final TomCancellationSource source = TomCancellationSource();
      int chunks = 0;
      await expectLater(
        extractor.audio(video, cancel: source.token).forEach((_) {
          if (++chunks == 3) source.cancel('enough');
        }),
        throwsA(isA<TomOperationCancelled>()),
      );
      expect(backend.open, isEmpty);
      expect(backend.calls.where((c) => c == 'audioRead').length, lessThan(20));

      // A subscription cancelled closes the reader too.
      final StreamSubscription<AudioChunk> subscription = extractor
          .audio(video)
          .listen(null);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      await subscription.cancel();
      expect(backend.open, isEmpty);
    });

    test('to a WAV file, or to bytes in a browser', () async {
      final FakeExtractBackend backend = FakeExtractBackend();
      final PlatformMediaExtractor extractor = PlatformMediaExtractor(
        backend: backend,
      );
      final MediaSource file = await extractor.audioToWav(
        video,
        path: '/out/a.wav',
      );
      expect(file, const MediaSource.file('/out/a.wav'));
      expect(backend.files['/out/a.wav']!.length, closeTo(44 + 320000, 4));
      expect(backend.calls, containsAllInOrder(['wavOpen', 'wavClose']));
      expect(extractor.audioToWav(video), throwsA(isA<ArgumentError>()));

      final PlatformMediaExtractor browser = PlatformMediaExtractor(
        backend: FakeExtractBackend(hasFiles: false),
      );
      final MediaSource bytes = await browser.audioToWav(
        video,
        format: const PcmFormat(sampleRate: 8000),
      );
      final Uint8List wav = (bytes as MediaBytesSource).bytes;
      final facts = (await readMediaHeader(MemoryMediaByteReader(wav)))!;
      expect([facts.sampleRate, facts.channels], [8000, 1]);
      expect(facts.duration!.inMilliseconds, closeTo(10000, 1));
    });
  });

  group('frames', () {
    test('exact, or the key frame before', () async {
      final FakeExtractBackend backend = FakeExtractBackend();
      final PlatformMediaExtractor extractor = PlatformMediaExtractor(
        backend: backend,
      );
      final MediaFrame exact = await extractor.frame(
        video,
        at: const Duration(milliseconds: 3367),
      );
      expect(exact.time, const Duration(microseconds: 3366666));
      expect(exact.exact, isTrue);
      final MediaFrame key = await extractor.frame(
        video,
        at: const Duration(milliseconds: 3367),
        exact: false,
        maxWidth: 160,
      );
      expect(key.time, const Duration(seconds: 2));
      expect([key.width, key.height], [160, 120]);
      expect(backend.open, isEmpty);
    });

    test('a strip opens the file once', () async {
      final FakeExtractBackend backend = FakeExtractBackend();
      final PlatformMediaExtractor extractor = PlatformMediaExtractor(
        backend: backend,
      );
      final List<MediaProgress> progress = [];
      final List<MediaFrame> frames = await extractor
          .frames(
            video,
            times: intervalTimes(
              const Duration(seconds: 1),
              end: const Duration(seconds: 10),
            ),
            onProgress: progress.add,
          )
          .toList();
      expect(frames, hasLength(10));
      expect(backend.calls.where((c) => c == 'framesOpen'), hasLength(1));
      expect(progress.last.fraction, 1);
      backend.calls.clear();
      final List<MediaFrame> strip = await extractor.thumbnails(
        video,
        count: 5,
      );
      expect(strip.map((f) => f.width), everyElement(160));
      expect(strip.map((f) => f.exact), everyElement(isFalse));
      expect(backend.calls.where((c) => c == 'framesOpen'), hasLength(1));
    });
  });

  group('what the platform says', () {
    test('the facts', () async {
      final MediaInfo info = await PlatformMediaExtractor(
        backend: FakeExtractBackend(),
      ).info(video);
      expect(info.duration, const Duration(seconds: 10));
      expect([info.width, info.height, info.frameRate], [320, 240, 30]);
      expect(
        [info.audioCodec, info.sampleRate, info.channels],
        ['aac', 44100, 2],
      );
    });

    test('a file the platform cannot read fails with its reason', () async {
      final FakeExtractBackend backend = FakeExtractBackend();
      backend.unsupported['/media/video.webm'] =
          'AVFoundation finds no audio or video track in this file';
      final PlatformMediaExtractor extractor = PlatformMediaExtractor(
        backend: backend,
      );
      const MediaSource webm = MediaSource.file('/media/video.webm');
      for (final Future<Object?> Function() call in [
        () => extractor.info(webm),
        () => extractor.audio(webm).toList(),
        () => extractor.frame(webm, at: Duration.zero),
      ]) {
        await expectLater(
          call(),
          throwsA(
            isA<MediaUnsupported>().having(
              (e) => e.detail,
              'detail',
              contains('AVFoundation'),
            ),
          ),
        );
      }
    });

    test('the platform\'s error codes become typed errors', () {
      expect(
        mapPlatformError(PlatformException(code: 'tooLong', message: 'x')),
        isA<MediaUnsupported>().having(
          (e) => e.message,
          'message',
          contains('too long for this browser'),
        ),
      );
      expect(
        mapPlatformError(PlatformException(code: 'notFound')),
        isA<MediaFailed>(),
      );
      expect(
        mapPlatformError(PlatformException(code: 'failed', message: 'x')),
        isA<MediaFailed>().having((e) => e.detail, 'detail', 'x'),
      );
    });

    test('capabilities name what is missing', () async {
      final ExtractorCapabilities can = await PlatformMediaExtractor(
        backend: FakeExtractBackend(
          requirements: ['gstreamer1.0-libav, for MP4, MOV and MKV'],
        ),
      ).capabilities();
      expect(can.available, isTrue);
      expect(can.requirements.single, contains('libav'));
      final ExtractorCapabilities none = await PlatformMediaExtractor(
        backend: FakeExtractBackend(unavailable: 'GStreamer is not installed.'),
      ).capabilities();
      expect(none.available, isFalse);
      expect(none.reason, 'GStreamer is not installed.');
    });

    test('a disposed extractor refuses', () async {
      final PlatformMediaExtractor extractor = PlatformMediaExtractor(
        backend: FakeExtractBackend(),
      );
      await extractor.dispose();
      expect(extractor.capabilities(), throwsA(isA<MediaFailed>()));
    });
  });

  test('a platform answer becomes MediaInfo', () {
    final MediaInfo info = mediaInfoOf({
      'hasAudio': true,
      'hasVideo': false,
      'durationUs': 41920000,
      'audioCodec': 'flac',
    });
    expect(info.duration, const Duration(milliseconds: 41920));
    expect(info.hasVideo, isFalse);
    expect(wavHeader(PcmFormat.speech, 32000).length, 44);
  });

  test('sound stops where the file says it ends, before the padding', () async {
    final PlatformMediaExtractor extractor = PlatformMediaExtractor(
      backend: FakeExtractBackend(
        duration: const Duration(seconds: 2),
        statedEnd: const Duration(milliseconds: 1950),
      ),
    );
    int frames = 0;
    Duration? last;
    await for (final AudioChunk chunk in extractor.audio(
      MediaSource.file('/media/padded.mp4'),
    )) {
      frames += chunk.samples.length;
      last = chunk.end;
    }
    expect(frames, 16000 * 1950 ~/ 1000);
    expect(last, const Duration(milliseconds: 1950));
  });
}
