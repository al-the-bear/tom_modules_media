import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_media_analysis_sherpa/tom_media_analysis_sherpa.dart';
import 'package:tom_media_model_store/tom_media_model_store.dart'
    show ModelDownload;
import 'package:tom_media_sherpa/testing.dart'
    show
        FakeSherpaEngine,
        SherpaChannelEngine,
        SherpaEvent,
        SherpaTurn,
        sherpaFormat;

/// A model whose files lie under `/models/<id>/`.
LocalModel local(MediaModel model) =>
    LocalModel(model, (String path) => '/models/${model.id}/$path');

/// [loud] as stretches of a 440 Hz tone at 0.5 between silence, at 16 kHz
/// in chunks of [chunk] samples.
Stream<AudioChunk> sound(
  List<(double, double)> loud,
  double seconds, {
  int chunk = 4000,
  PcmFormat format = PcmFormat.speech,
}) async* {
  final int frames = (seconds * format.sampleRate).round();
  final Float32List all = Float32List(frames * format.channels);
  for (final (double from, double to) in loud) {
    for (
      int i = (from * format.sampleRate).round();
      i < (to * format.sampleRate).round() && i < frames;
      i++
    ) {
      final double x = 0.5 * math.sin(2 * math.pi * 440 * i / 16000);
      for (int c = 0; c < format.channels; c++) {
        all[i * format.channels + c] = x;
      }
    }
  }
  for (int at = 0; at < all.length; at += chunk * format.channels) {
    yield AudioChunk(
      format: format,
      samples: Float32List.sublistView(
        all,
        at,
        math.min(all.length, at + chunk * format.channels),
      ),
      start: format.durationOf(at ~/ format.channels),
    );
  }
}

void main() {
  group('the catalogue', () {
    test('every model names its licence, size and SHA-256', () {
      for (final MediaModel m in SherpaAnalysisModels.all) {
        expect(m.licence, isIn(['MIT', 'Apache-2.0']), reason: m.id);
        for (final ModelDownload d in m.downloads) {
          expect(d.size, greaterThan(0));
          expect(d.sha256, hasLength(64));
        }
        expect(m.baseUrl.host, 'github.com');
        for (final ModelDownload d in m.downloads) {
          expect(d.files, isNotEmpty);
        }
      }
      expect(SherpaAnalysisModels.all.first, sileroVad);
      expect(
        SherpaAnalysisModels.cedMini.file('model.int8.onnx').size,
        10451715,
      );
      expect(
        SherpaAnalysisModels.cedMini.file('class_labels_indices.csv').size,
        14675,
      );
    });
  });

  group('speech stretches', () {
    test('finds each stretch and reports progress', () async {
      final SherpaSpeechDetector detector = await SherpaSpeechDetector.open(
        local(sileroVad),
        engine: FakeSherpaEngine(),
      );
      expect(detector.inputFormat, sherpaFormat);
      expect((await detector.capabilities()).available, isTrue);
      final List<MediaProgress> progress = [];
      final List<TimeSpan> found = await detector.detect(
        sound([(1, 2), (3, 4.5)], 6),
        onProgress: progress.add,
      );
      expect(found, hasLength(2));
      expect(found[0].start.inMilliseconds, closeTo(1000, 40));
      expect(found[0].end.inMilliseconds, closeTo(2000, 40));
      expect(found[1].start.inMilliseconds, closeTo(3000, 40));
      expect(progress.last.done, const Duration(seconds: 6));
      expect(progress.last.total, const Duration(seconds: 6));
    });

    test('averages the channels of 16 kHz stereo', () async {
      final SherpaSpeechDetector detector = SherpaSpeechDetector(
        local(sileroVad),
        engine: FakeSherpaEngine(),
      );
      final List<TimeSpan> found = await detector.detect(
        sound(
          [(1, 2)],
          3,
          format: const PcmFormat(sampleRate: 16000, channels: 2),
        ),
      );
      expect(found, hasLength(1));
    });

    test('refuses another rate, naming PcmFormat.speech', () async {
      final SherpaSpeechDetector detector = SherpaSpeechDetector(
        local(sileroVad),
        engine: FakeSherpaEngine(),
      );
      await expectLater(
        detector.detect(
          sound([(0, 1)], 1, format: const PcmFormat(sampleRate: 48000)),
        ),
        throwsA(
          isA<MediaUnsupported>().having(
            (MediaUnsupported e) => e.detail,
            'detail',
            contains('PcmFormat.speech'),
          ),
        ),
      );
    });

    test('a sample that is not a number is refused, not sent on', () async {
      final FakeSherpaEngine engine = FakeSherpaEngine();
      final Float32List samples = Float32List(1600)..[800] = double.nan;
      await expectLater(
        SherpaSpeakerAnalyzer(
          segmentation: local(SherpaAnalysisModels.speakerSegmentation),
          embedding: local(SherpaAnalysisModels.speakerEmbedding),
          engine: engine,
        ).separate(
          Stream.value(AudioChunk(format: PcmFormat.speech, samples: samples)),
        ),
        throwsA(
          isA<MediaFailed>().having(
            (MediaFailed e) => e.detail,
            'detail',
            contains('sample 800'),
          ),
        ),
      );
    });

    test('a cancelled detection throws and frees its detector', () async {
      final TomCancellationSource source = TomCancellationSource();
      final SherpaSpeechDetector detector = SherpaSpeechDetector(
        local(sileroVad),
        engine: FakeSherpaEngine(),
      );
      await expectLater(
        detector.detect(
          sound([(1, 2)], 6),
          cancel: source.token,
          onProgress: (MediaProgress p) {
            if (p.done >= const Duration(seconds: 1)) source.cancel('enough');
          },
        ),
        throwsA(isA<TomOperationCancelled>()),
      );
      // The next run starts afresh.
      expect(await detector.detect(sound([(1, 2)], 3)), hasLength(1));
    });

    test('an engine that cannot load the model is unavailable', () async {
      int opens = 0;
      final SherpaSpeechDetector detector = SherpaSpeechDetector(
        local(sileroVad),
        engine: SherpaChannelEngine(
          runsIn: 'test',
          threads: 1,
          stop: () async {},
          send: (String op, Map<String, Object?> args) async {
            if (op == 'openDetector' && opens++ == 0) {
              throw const MediaFailed('Silero VAD cannot be loaded.');
            }
            return op == 'accept' || op == 'flush' ? <Object?>[] : null;
          },
        ),
      );
      final MediaCapability c = await detector.capabilities();
      expect(c.available, isFalse);
      expect(c.reason, contains('Silero'));
      // A failed load is tried again on the next call.
      expect((await detector.capabilities()).available, isTrue);
    });

    test('a disposed detector refuses', () async {
      final SherpaSpeechDetector detector = SherpaSpeechDetector(
        local(sileroVad),
        engine: FakeSherpaEngine(),
      );
      await detector.dispose();
      expect((await detector.capabilities()).available, isFalse);
      await expectLater(
        detector.detect(sound([], 1)),
        throwsA(isA<MediaFailed>()),
      );
    });
  });

  group('who speaks when', () {
    test('names the speakers S1, S2 in the order they first speak', () {
      final List<SpeakerTurn> turns = speakerTurnsOf(const [
        (start: 4.0, end: 5.0, speaker: 0),
        (start: 1.0, end: 2.0, speaker: 3),
        (start: 2.5, end: 3.5, speaker: 0),
      ]);
      expect(turns.map((SpeakerTurn t) => t.speaker), ['S1', 'S2', 'S2']);
      expect(turns.first.span.start, const Duration(seconds: 1));
    });

    test('separates the whole sound into turns', () async {
      final SherpaSpeakerAnalyzer analyzer = await SherpaSpeakerAnalyzer.open(
        segmentation: local(SherpaAnalysisModels.speakerSegmentation),
        embedding: local(SherpaAnalysisModels.speakerEmbedding),
        engine: FakeSherpaEngine(),
      );
      final List<MediaProgress> progress = [];
      final List<SpeakerTurn> turns = await analyzer.separate(
        sound([(1, 2), (3, 4), (5, 6)], 7),
        onProgress: progress.add,
      );
      expect(turns.map((SpeakerTurn t) => t.speaker), ['S1', 'S2', 'S1']);
      expect(progress.last.total, const Duration(seconds: 7));
      // Joined with a transcript's segments by overlap.
      final MediaTranscript joined = MediaTranscript(
        engine: 'test',
        segments: const [
          TranscriptSegment(
            start: Duration(milliseconds: 900),
            end: Duration(milliseconds: 2100),
            text: 'one',
          ),
          TranscriptSegment(
            start: Duration(milliseconds: 2900),
            end: Duration(milliseconds: 4100),
            text: 'two',
          ),
        ],
      ).withSpeakers(turns);
      expect(joined.segments.map((TranscriptSegment s) => s.speaker), [
        'S1',
        'S2',
      ]);
    });

    test('the number of speakers reaches the engine, -1 without', () async {
      final List<Map<String, Object?>> opened = [];
      final SherpaChannelEngine engine = SherpaChannelEngine(
        runsIn: 'test',
        threads: 1,
        stop: () async {},
        send: (String op, Map<String, Object?> args) async {
          if (op == 'openDiarizer') opened.add(args);
          return op == 'diarize' ? <Object?>[0.5, 1.5, 0] : null;
        },
      );
      final SherpaSpeakerAnalyzer analyzer = SherpaSpeakerAnalyzer(
        segmentation: local(SherpaAnalysisModels.speakerSegmentation),
        embedding: local(SherpaAnalysisModels.speakerEmbedding),
        engine: engine,
      );
      await analyzer.separate(sound([], 1));
      await analyzer.separate(sound([], 1), speakers: 2);
      await analyzer.separate(sound([], 1), speakers: 2);
      expect(opened.map((Map<String, Object?> a) => a['speakers']), [-1, 2]);
      expect(
        opened.first['segmentation'],
        '/models/pyannote-segmentation-3-0/model.int8.onnx',
      );
      expect(
        opened.first['embedding'],
        '/models/3dspeaker-campplus-en/'
        '3dspeaker_speech_campplus_sv_en_voxceleb_16k.onnx',
      );
      expect(
        () => analyzer.separate(sound([], 1), speakers: 0),
        throwsArgumentError,
      );
    });
  });

  group('sound events', () {
    test('ten-second windows, each class its highest probability', () async {
      final FakeSherpaEngine engine = FakeSherpaEngine();
      final SherpaSoundEventAnalyzer analyzer =
          await SherpaSoundEventAnalyzer.open(
            local(SherpaAnalysisModels.cedMini),
            engine: engine,
          );
      // 25 s: two whole windows and one of five seconds.
      final List<SoundEvent> events = await analyzer.tag(
        sound([(12, 13)], 25),
        top: 2,
      );
      expect(engine.tagged.map((Float32List w) => w.length), [
        160000,
        160000,
        80000,
      ]);
      expect(events.map((SoundEvent e) => e.name), ['Silence', 'Speech']);
      expect(events.first.probability, 1);
      expect(events.last.probability, closeTo(0.5, 0.01));
    });

    test('a last window under a second is left out', () async {
      final FakeSherpaEngine engine = FakeSherpaEngine();
      final SherpaSoundEventAnalyzer analyzer = SherpaSoundEventAnalyzer(
        local(SherpaAnalysisModels.cedMini),
        engine: engine,
      );
      await analyzer.tag(sound([], 10.5));
      expect(engine.tagged, hasLength(1));
      engine.tagged.clear();
      await analyzer.tag(sound([], 0.5));
      expect(engine.tagged.single.length, 8000);
    });

    test('asks each window for more classes than it reports', () async {
      final List<int> asked = [];
      final SherpaSoundEventAnalyzer analyzer = SherpaSoundEventAnalyzer(
        local(SherpaAnalysisModels.cedMini),
        engine: FakeSherpaEngine(
          tag: (Float32List s) {
            asked.add(s.length);
            return const <SherpaEvent>[(name: 'Music', probability: 0.9)];
          },
        ),
      );
      expect((await analyzer.tag(sound([], 3), top: 1)).single.name, 'Music');
      expect(asked, [48000]);
    });

    test('in the browser it is unavailable with the reason', () async {
      final SherpaSoundEventAnalyzer analyzer = SherpaSoundEventAnalyzer(
        local(SherpaAnalysisModels.cedMini),
        engine: FakeSherpaEngine(tagsSoundEvents: false),
      );
      final MediaCapability c = await analyzer.capabilities();
      expect(c.available, isFalse);
      expect(c.reason, contains('WebAssembly'));
      await expectLater(
        analyzer.tag(sound([], 1)),
        throwsA(isA<MediaUnavailable>()),
      );
    });
  });

  test('the turns of the engine keep their order and times', () {
    const List<SherpaTurn> raw = [(start: 0.25, end: 1.5, speaker: 1)];
    expect(
      speakerTurnsOf(raw).single.span.end,
      const Duration(milliseconds: 1500),
    );
  });
}
