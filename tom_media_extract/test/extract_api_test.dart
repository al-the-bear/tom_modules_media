/// The extraction API through its fake: facts, sound in exact chunks,
/// frames, strips, and what cannot be read.
library;

import 'package:test/test.dart';
import 'package:tom_media_extract/testing.dart';

void main() {
  const source = MediaSource.file('/tmp/talk.mp4');

  test('capabilities say what is offered, and an unavailable extractor '
      'offers nothing', () {
    const can = ExtractorCapabilities.available(
      streamsLongMedia: false,
      requirements: ['gstreamer1.0-libav'],
    );
    expect(can.toJson(), {
      'available': true,
      'audio': true,
      'frames': true,
      'streamsLongMedia': false,
      'requirements': ['gstreamer1.0-libav'],
    });
    const cannot = ExtractorCapabilities.unavailable('No GStreamer.');
    expect(
      (cannot.audio, cannot.frames, cannot.streamsLongMedia),
      (false, false, false),
    );
    expect(cannot.ensure, throwsA(isA<MediaUnavailable>()));
  });

  test('thumbnail times are the middles of equal parts', () {
    expect(thumbnailTimes(const Duration(seconds: 10), 5), const [
      Duration(seconds: 1),
      Duration(seconds: 3),
      Duration(seconds: 5),
      Duration(seconds: 7),
      Duration(seconds: 9),
    ]);
    expect(thumbnailTimes(const Duration(seconds: 10), 0), isEmpty);
  });

  test('interval times run from the start up to, not including, the end', () {
    expect(
      intervalTimes(
        const Duration(seconds: 2),
        end: const Duration(seconds: 6),
      ),
      const [Duration.zero, Duration(seconds: 2), Duration(seconds: 4)],
    );
    expect(
      intervalTimes(
        const Duration(seconds: 5),
        start: const Duration(seconds: 1),
        end: const Duration(seconds: 7),
      ),
      const [Duration(seconds: 1), Duration(seconds: 6)],
    );
    expect(
      () => intervalTimes(Duration.zero, end: const Duration(seconds: 1)),
      throwsArgumentError,
    );
  });

  group('the fake extractor', () {
    test('gives the facts scripted', () async {
      final MediaExtractor extract = FakeMediaExtractor();
      final info = await extract.info(source);
      expect(info.duration, const Duration(seconds: 10));
      expect(info.videoCodec, 'h264');
      expect((await extract.capabilities()).available, isTrue);
    });

    test('yields the sound in chunks without gap or overlap', () async {
      final extract = FakeMediaExtractor(
        mediaInfo: const MediaInfo(
          hasAudio: true,
          hasVideo: false,
          duration: Duration(milliseconds: 2500),
        ),
        sample: (frame, channel) => frame.isEven ? 0.5 : -0.5,
      );
      final progress = <double?>[];
      final chunks = await extract
          .audio(source, onProgress: (p) => progress.add(p.fraction))
          .toList();
      expect(chunks.map((c) => c.frames), [16000, 16000, 8000]);
      for (int i = 1; i < chunks.length; i++) {
        expect(chunks[i].start, chunks[i - 1].end);
      }
      expect(chunks.last.end, const Duration(milliseconds: 2500));
      expect(chunks.first.samples.take(4), [0.5, -0.5, 0.5, -0.5]);
      expect(chunks[1].samples.first, 0.5, reason: 'frame 16000 is even');
      expect(progress, [0.4, 0.8, 1.0]);
      expect(extract.calls, ['audio(talk.mp4)']);
    });

    test('yields a range exact to the sample, in the format asked '
        'for', () async {
      final extract = FakeMediaExtractor();
      const format = PcmFormat(sampleRate: 48000, channels: 2);
      final chunks = await extract
          .audio(
            source,
            format: format,
            start: const Duration(milliseconds: 9500),
            duration: const Duration(seconds: 3),
          )
          .toList();
      expect(chunks, hasLength(1), reason: 'the sound ends at 10 s');
      expect(chunks.single.format, format);
      expect(chunks.single.start, const Duration(milliseconds: 9500));
      expect(chunks.single.frames, 24000);
      expect(chunks.single.samples, hasLength(48000));
      final middle = await extract
          .audio(
            source,
            start: const Duration(seconds: 2),
            duration: const Duration(milliseconds: 1500),
          )
          .toList();
      expect(middle.map((c) => c.frames), [16000, 8000]);
      expect(middle.last.end, const Duration(milliseconds: 3500));
    });

    test('gives frames that say their time, exact or not, scaled when '
        'asked', () async {
      final extract = FakeMediaExtractor();
      final exact = await extract.frame(
        source,
        at: const Duration(milliseconds: 3367),
      );
      expect(exact.time, const Duration(milliseconds: 3367));
      expect((exact.width, exact.height, exact.exact), (320, 240, true));
      final key = await extract.frame(
        source,
        at: const Duration(seconds: 4),
        exact: false,
        maxWidth: 160,
        format: MediaImageFormat.png,
      );
      expect((key.width, key.height, key.exact), (160, 120, false));
      expect(key.format, MediaImageFormat.png);
      expect(key.bytes, isNot(exact.bytes));
    });

    test('streams frames at given times and a strip of thumbnails', () async {
      final extract = FakeMediaExtractor();
      final times = intervalTimes(
        const Duration(seconds: 4),
        end: const Duration(seconds: 10),
      );
      final frames = await extract.frames(source, times: times).toList();
      expect(frames.map((f) => f.time), times);
      final strip = await extract.thumbnails(source, count: 5);
      expect(
        strip.map((f) => f.time),
        thumbnailTimes(const Duration(seconds: 10), 5),
      );
      expect(strip.every((f) => f.width == 160), isTrue);
      expect(strip.every((f) => !f.exact), isTrue);
    });

    test('writes a WAV file where there is a path, bytes where not', () async {
      final extract = FakeMediaExtractor();
      expect(
        await extract.audioToWav(source, path: '/tmp/out.wav'),
        const MediaSource.file('/tmp/out.wav'),
      );
      final bytes = await extract.audioToWav(source);
      expect(bytes, isA<MediaBytesSource>());
      expect((bytes as MediaBytesSource).mimeType, 'audio/wav');
    });

    test('a file the platform cannot read fails with its reason on every '
        'call', () async {
      final extract = FakeMediaExtractor();
      const webm = MediaSource.file('/tmp/browser.webm');
      extract.unsupported[webm] = 'AVFoundation finds no track';
      final matcher = throwsA(
        isA<MediaUnsupported>().having(
          (e) => e.detail,
          'detail',
          'AVFoundation finds no track',
        ),
      );
      await expectLater(extract.info(webm), matcher);
      await expectLater(extract.audio(webm).toList(), matcher);
      await expectLater(extract.frame(webm, at: Duration.zero), matcher);
      await expectLater(extract.thumbnails(webm, count: 3), matcher);
      expect((await extract.info(source)).hasVideo, isTrue);
    });

    test('a sound file has no frames', () async {
      final extract = FakeMediaExtractor(
        mediaInfo: const MediaInfo(hasAudio: true, hasVideo: false),
      );
      await expectLater(
        extract.frame(source, at: Duration.zero),
        throwsA(isA<MediaUnsupported>()),
      );
      await expectLater(
        extract.frames(source, times: const [Duration.zero]).toList(),
        throwsA(isA<MediaUnsupported>()),
      );
    });

    test('an unavailable extractor refuses with its reason', () async {
      final extract = FakeMediaExtractor(
        capability: const ExtractorCapabilities.unavailable(
          'GStreamer is not installed.',
        ),
      );
      await expectLater(
        extract.info(source),
        throwsA(
          isA<MediaUnavailable>().having(
            (e) => e.message,
            'message',
            'GStreamer is not installed.',
          ),
        ),
      );
    });

    test('cancelling stops a stream between chunks and refuses a '
        'call', () async {
      final extract = FakeMediaExtractor();
      final cancel = TomCancellationSource();
      final seen = <AudioChunk>[];
      await expectLater(
        extract.audio(source, cancel: cancel.token).forEach((chunk) {
          seen.add(chunk);
          if (seen.length == 3) {
            cancel.cancel('enough');
          }
        }),
        throwsA(isA<TomOperationCancelled>()),
      );
      expect(seen, hasLength(3));
      await expectLater(
        extract.info(source, cancel: cancel.token),
        throwsA(isA<TomOperationCancelled>()),
      );
      await extract.dispose();
      expect(extract.disposed, isTrue);
    });
  });
}
