/// The analysis API through its fakes: the four kinds of analyzer and the
/// stream helper of the signal analyzer.
library;

import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:tom_media_analysis/testing.dart';

Stream<AudioChunk> sound(
  int seconds, {
  PcmFormat format = PcmFormat.speech,
}) async* {
  for (int s = 0; s < seconds; s++) {
    yield AudioChunk(
      format: format,
      samples: Float32List(format.sampleRate * format.channels),
      start: Duration(seconds: s),
    );
  }
}

void main() {
  group('the signal analyzer', () {
    test('is fed chunk by chunk and gives its figures at the end', () {
      final MediaSignalAnalyzer analyzer = FakeSignalAnalyzer();
      for (int s = 0; s < 3; s++) {
        analyzer.add(
          AudioChunk(
            format: PcmFormat.speech,
            samples: Float32List(16000),
            start: Duration(seconds: s),
          ),
        );
      }
      final result = analyzer.finish();
      expect(result.duration, const Duration(seconds: 3));
      expect(result.loudness.integrated, -23);
      expect(result.peakDbfs, -6);
      expect(
        () => analyzer.add(
          AudioChunk(format: PcmFormat.speech, samples: Float32List(1)),
        ),
        throwsStateError,
      );
    });

    test('refuses a chunk whose format differs from the first', () {
      final analyzer = FakeSignalAnalyzer()
        ..add(AudioChunk(format: PcmFormat.speech, samples: Float32List(4)));
      expect(
        () => analyzer.add(
          AudioChunk(
            format: const PcmFormat(sampleRate: 48000),
            samples: Float32List(4),
          ),
        ),
        throwsArgumentError,
      );
    });

    test('analyses a whole stream with progress against the total', () async {
      final analyzer = FakeSignalAnalyzer();
      final fractions = <double?>[];
      final result = await analyzer.analyze(
        sound(4),
        total: const Duration(seconds: 4),
        onProgress: (p) => fractions.add(p.fraction),
      );
      expect(result.duration, const Duration(seconds: 4));
      expect(fractions, [0.25, 0.5, 0.75, 1.0]);
      expect(analyzer.added, hasLength(4));
      expect(analyzer.finished, isTrue);
    });

    test('a cancelled stream ends with the cancellation and no '
        'result', () async {
      final analyzer = FakeSignalAnalyzer();
      final cancel = TomCancellationSource();
      await expectLater(
        analyzer.analyze(
          sound(10),
          cancel: cancel.token,
          onProgress: (p) {
            if (p.done == const Duration(seconds: 2)) {
              cancel.cancel('user');
            }
          },
        ),
        throwsA(isA<TomOperationCancelled>()),
      );
      expect(analyzer.added, hasLength(2));
      expect(analyzer.finished, isFalse);
    });
  });

  group('the music analyzer', () {
    test('is fed a stream and gives two candidates for tempo and '
        'key', () async {
      final MediaMusicAnalyzer analyzer = FakeMusicAnalyzer();
      final fractions = <double?>[];
      final result = await analyzer.analyze(
        sound(2),
        total: const Duration(seconds: 2),
        onProgress: (p) => fractions.add(p.fraction),
      );
      expect(result.duration, const Duration(seconds: 2));
      expect(fractions, [0.5, 1.0]);
      expect(result.tempo!.bpm, 120);
      expect(result.tempo!.alternative, 60);
      expect(result.key!.key.name, 'C');
      expect(result.key!.alternative.name, 'Am');
      expect(
        () => analyzer.add(
          AudioChunk(format: PcmFormat.speech, samples: Float32List(1)),
        ),
        throwsStateError,
      );
    });

    test('answers no figures where the script says there are none and '
        'stops on cancellation', () async {
      final analyzer = FakeMusicAnalyzer(
        result: const MusicAnalysis(duration: Duration.zero),
      );
      final result = await analyzer.analyze(sound(1));
      expect(result.tempo, isNull);
      expect(result.key, isNull);
      final cancel = TomCancellationSource()..cancel('user');
      await expectLater(
        FakeMusicAnalyzer().analyze(sound(3), cancel: cancel.token),
        throwsA(isA<TomOperationCancelled>()),
      );
    });

    test('a refused capability is raised when fed', () {
      final analyzer = FakeMusicAnalyzer(
        capability: const MediaCapability.unavailable('no music here'),
      );
      expect(
        () => analyzer.add(
          AudioChunk(format: PcmFormat.speech, samples: Float32List(1)),
        ),
        throwsA(isA<MediaUnavailable>()),
      );
    });
  });

  group('the model-based analyzers', () {
    test('a speech detector answers stretches', () async {
      const stretches = [
        TimeSpan(Duration(seconds: 1), Duration(seconds: 3)),
        TimeSpan(Duration(seconds: 5), Duration(seconds: 6)),
      ];
      final MediaSpeechDetector detector = FakeSpeechDetector(
        stretches: stretches,
      );
      expect(detector.inputFormat, PcmFormat.speech);
      expect(await detector.detect(sound(7)), stretches);
      expect((detector as FakeSpeechDetector).heard, const [
        Duration(seconds: 7),
      ]);
    });

    test('a speaker analyzer answers turns that join with a '
        'transcript', () async {
      const turns = [
        SpeakerTurn(
          span: TimeSpan(Duration.zero, Duration(seconds: 2)),
          speaker: 'S1',
        ),
        SpeakerTurn(
          span: TimeSpan(Duration(seconds: 2), Duration(seconds: 4)),
          speaker: 'S2',
        ),
      ];
      final analyzer = FakeSpeakerAnalyzer(turns: turns);
      final found = await analyzer.separate(sound(4), speakers: 2);
      expect(analyzer.speakerCounts, [2]);
      const transcript = MediaTranscript(
        segments: [
          TranscriptSegment(
            start: Duration.zero,
            end: Duration(milliseconds: 1800),
            text: 'Good morning.',
          ),
          TranscriptSegment(
            start: Duration(milliseconds: 2100),
            end: Duration(seconds: 4),
            text: 'Morning.',
          ),
        ],
      );
      expect(
        transcript.withSpeakers(found).toText(),
        'S1: Good morning.\nS2: Morning.\n',
      );
    });

    test('a sound event analyzer answers the likeliest first, as many as '
        'asked', () async {
      final MediaSoundEventAnalyzer analyzer = FakeSoundEventAnalyzer(
        events: const [
          SoundEvent(name: 'Music', probability: 0.88),
          SoundEvent(name: 'Synthesizer', probability: 0.3),
          SoundEvent(name: 'Drum machine', probability: 0.28),
        ],
      );
      final two = await analyzer.tag(sound(1), top: 2);
      expect(two.map((e) => e.name), ['Music', 'Synthesizer']);
      expect(await analyzer.tag(sound(1)), hasLength(3));
    });

    test(
      'an analyzer that is not available here says so and refuses',
      () async {
        final MediaSoundEventAnalyzer analyzer = FakeSoundEventAnalyzer(
          capability: const MediaCapability.unavailable(
            'Sound events are not available in a browser.',
          ),
        );
        final can = await analyzer.capabilities();
        expect(can.available, isFalse);
        expect(can.reason, 'Sound events are not available in a browser.');
        await expectLater(
          analyzer.tag(sound(1)),
          throwsA(isA<MediaUnavailable>()),
        );
        final signal = FakeSignalAnalyzer(
          capability: const MediaCapability.unavailable('no'),
        );
        expect(
          () => signal.add(
            AudioChunk(format: PcmFormat.speech, samples: Float32List(1)),
          ),
          throwsA(isA<MediaUnavailable>()),
        );
      },
    );

    test('every analyzer is cancelled by its token and disposed', () async {
      final cancel = TomCancellationSource()..cancel('user');
      final detector = FakeSpeechDetector();
      final speakers = FakeSpeakerAnalyzer();
      final events = FakeSoundEventAnalyzer();
      await expectLater(
        detector.detect(sound(2), cancel: cancel.token),
        throwsA(isA<TomOperationCancelled>()),
      );
      await expectLater(
        speakers.separate(sound(2), cancel: cancel.token),
        throwsA(isA<TomOperationCancelled>()),
      );
      await expectLater(
        events.tag(sound(2), cancel: cancel.token),
        throwsA(isA<TomOperationCancelled>()),
      );
      await expectLater(
        detector.capabilities(cancel: cancel.token),
        throwsA(isA<TomOperationCancelled>()),
      );
      for (final MediaAnalyzer analyzer in [detector, speakers, events]) {
        await analyzer.dispose();
      }
      expect([
        detector.disposed,
        speakers.disposed,
        events.disposed,
      ], everyElement(isTrue));
      expect(detector.heard, isEmpty);
    });
  });
}
