/// The level evening and the stretches of speech, over the fake engine.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_media_sherpa/testing.dart';

/// [seconds] of a 300 Hz tone at [db] dBFS (RMS), 16 kHz.
Float32List tone(double seconds, double db) {
  final double amplitude = math.pow(10, db / 20) * math.sqrt2;
  return Float32List.fromList([
    for (int i = 0; i < (seconds * 16000).round(); i++)
      amplitude * math.sin(2 * math.pi * 300 * i / 16000),
  ]);
}

/// [seconds] of syllables: 200 ms of tone at [db] dBFS, 100 ms of [gap].
Float32List syllables(double seconds, double db, {Float32List? gap}) {
  final Float32List t = tone(seconds, db);
  for (int i = 0; i < t.length; i++) {
    if (i % 4800 >= 3200) t[i] = gap == null ? 0 : gap[i % gap.length];
  }
  return t;
}

/// RMS over the tone parts only (the syllables), in dBFS.
double syllableDb(Float32List s, int from, int to) {
  double sum = 0;
  int n = 0;
  for (int i = from; i < to; i++) {
    if (i % 4800 < 3200) {
      sum += s[i] * s[i];
      n++;
    }
  }
  return 10 * math.log(sum / n) / math.ln10;
}

double rmsDb(Float32List s, [int from = 0, int? to]) {
  final int end = to ?? s.length;
  double sum = 0;
  for (int i = from; i < end; i++) {
    sum += s[i] * s[i];
  }
  return 10 * math.log(sum / (end - from)) / math.ln10;
}

Stream<AudioChunk> chunks(Float32List all, {int size = 4000}) async* {
  for (int at = 0; at < all.length; at += size) {
    yield AudioChunk(
      format: sherpaFormat,
      samples: Float32List.sublistView(
        all,
        at,
        math.min(all.length, at + size),
      ),
      start: sherpaFormat.durationOf(at),
    );
  }
}

Float32List join(List<Float32List> parts) {
  final Float32List out = Float32List(
    parts.fold(0, (int n, Float32List p) => n + p.length),
  );
  int at = 0;
  for (final Float32List p in parts) {
    out.setAll(at, p);
    at += p.length;
  }
  return out;
}

void main() {
  group('LevelEvener', () {
    test('a quiet sentence after a loud one is raised to the band around '
        'the target within a second; the loud one is left as it is', () {
      final Float32List evened = LevelEvener().process(
        join([syllables(3, -8), syllables(3, -42)]),
      );
      // The last two seconds of each part: the loud one as it was, the
      // quiet one raised to the band's lower edge (measured over the
      // syllables; the evener measures the gaps too, so the syllables sit
      // a little above it).
      final double loud = syllableDb(evened, 14400, 48000);
      final double quiet = syllableDb(evened, 62400, 96000);
      expect(loud, closeTo(-8, 0.5));
      expect(quiet, closeTo(-32 + 1.8, 1.5));
    });

    test('silence is not raised, and the gain is bounded', () {
      final Float32List silence = LevelEvener().process(tone(2, -75));
      expect(rmsDb(silence), closeTo(-75, 0.5));
      final Float32List faint = LevelEvener().process(syllables(3, -58));
      // 38 dB below the target, raised to the band's lower edge.
      expect(syllableDb(faint, 14400, 48000), closeTo(-32 + 1.8, 1.5));
      // Speech near the target is left as it is.
      final Float32List fine = syllables(2, -22);
      expect(LevelEvener().process(fine), fine);
    });

    test('the noise of a pause is not raised towards the speech', () {
      // Speech 5 dB above noise, then three seconds of the noise alone.
      final Float32List noise = tone(1, -25);
      for (int i = 0; i < noise.length; i++) {
        noise[i] = noise[i] * ((i * 7919) % 13 - 6) / 6;
      }
      final Float32List sound = join([
        syllables(3, -20, gap: noise),
        join([noise, noise, noise]),
      ]);
      final Float32List evened = LevelEvener().process(sound);
      final double gainSpeech =
          syllableDb(evened, 14400, 48000) - syllableDb(sound, 14400, 48000);
      final double gainPause =
          rmsDb(evened, 64000, 96000) - rmsDb(sound, 64000, 96000);
      expect(gainPause, closeTo(gainSpeech, 1));
    });

    test('the output never clips beyond full scale', () {
      final Float32List out = LevelEvener().process(
        join([syllables(1, -50), tone(0.2, 0)]),
      );
      expect(out.every((double v) => v.abs() <= 1), isTrue);
    });

    test('a chunked stream is evened as the whole is', () {
      final Float32List all = join([syllables(1, -10), syllables(2, -35)]);
      final Float32List whole = LevelEvener().process(all);
      final LevelEvener evener = LevelEvener();
      final Float32List pieces = join([
        for (int at = 0; at < all.length; at += 777)
          evener.process(
            Float32List.sublistView(all, at, math.min(all.length, at + 777)),
          ),
      ]);
      for (int i = 0; i < all.length; i += 997) {
        expect(pieces[i], closeTo(whole[i], 1e-6));
      }
    });
  });

  group('SpeechStretcher', () {
    test(
      'stretches come with their times and a margin on both sides',
      () async {
        final FakeSherpaEngine engine = FakeSherpaEngine();
        final SpeechStretcher stretcher = SpeechStretcher(
          await engine.openDetector('vad.onnx'),
        );
        final Float32List sound = join([
          Float32List(16000),
          tone(2, -20),
          Float32List(32000),
          tone(1, -20),
          Float32List(16000),
        ]);
        final List<SpeechStretch> found = await stretcher
            .stretches(chunks(sound))
            .toList();
        expect(found, hasLength(2));
        // Speech from 1 s to 3 s, the fake's windows of 512 samples, widened
        // by 0.25 s.
        expect(found[0].start.inMilliseconds, closeTo(750, 40));
        expect(found[0].end.inMilliseconds, closeTo(3250, 40));
        expect(found[1].start.inMilliseconds, closeTo(4750, 40));
        expect(found[1].end.inMilliseconds, closeTo(6250, 40));
        expect(
          found[0].samples.length,
          sherpaFormat.framesIn(found[0].end - found[0].start),
        );
        // The samples are the sound's own, not the evened ones.
        final int at = sherpaFormat.framesIn(found[0].start);
        expect(found[0].samples[8000], sound[at + 8000]);
      },
    );

    test('a quiet speaker is found because the level is evened', () async {
      final Float32List sound = join([
        Float32List(16000),
        syllables(2, -10),
        Float32List(16000),
        syllables(2, -48),
        Float32List(16000),
      ]);
      Future<int> count({required bool even}) async {
        final FakeSherpaEngine engine = FakeSherpaEngine(speechAbove: 0.02);
        final SpeechStretcher s = SpeechStretcher(
          await engine.openDetector('vad.onnx'),
          evenLevel: even,
        );
        return (await s.stretches(chunks(sound)).toList()).length;
      }

      expect(await count(even: false), 1);
      expect(await count(even: true), 2);
    });

    test('long speech is cut at the detector\'s longest stretch', () async {
      final FakeSherpaEngine engine = FakeSherpaEngine();
      final SpeechStretcher stretcher = SpeechStretcher(
        await engine.openDetector(
          'vad.onnx',
          settings: const SherpaDetectorSettings(
            maxSpeech: Duration(seconds: 5),
          ),
        ),
        maxSpeech: const Duration(seconds: 5),
      );
      final List<SpeechStretch> found = await stretcher
          .stretches(chunks(tone(12, -20)))
          .toList();
      expect(found.length, greaterThanOrEqualTo(3));
      for (final SpeechStretch s in found) {
        expect(s.end - s.start, lessThanOrEqualTo(const Duration(seconds: 6)));
      }
    });

    test('sound in another format is refused', () async {
      final FakeSherpaEngine engine = FakeSherpaEngine();
      final SpeechStretcher stretcher = SpeechStretcher(
        await engine.openDetector('vad.onnx'),
      );
      final Stream<AudioChunk> stereo = Stream.value(
        AudioChunk(
          format: const PcmFormat(sampleRate: 44100, channels: 2),
          samples: Float32List(882),
        ),
      );
      await expectLater(
        stretcher.stretches(stereo).toList(),
        throwsA(isA<MediaUnsupported>()),
      );
    });

    test('cancelling stops the stretches', () async {
      final TomCancellationSource cancel = TomCancellationSource();
      final FakeSherpaEngine engine = FakeSherpaEngine();
      final SpeechStretcher stretcher = SpeechStretcher(
        await engine.openDetector('vad.onnx'),
      );
      int read = 0;
      await expectLater(
        stretcher
            .stretches(
              chunks(tone(10, -20)),
              cancel: cancel.token,
              onProgress: (Duration d) {
                read++;
                if (d > const Duration(seconds: 2)) cancel.cancel('enough');
              },
            )
            .toList(),
        throwsA(isA<TomOperationCancelled>()),
      );
      expect(read, lessThan(40));
    });
  });

  test('speaker turns come in time order with their speakers', () async {
    final SherpaDiarizer diarizer = await FakeSherpaEngine().openDiarizer(
      segmentation: 'segmentation.onnx',
      embedding: 'embedding.onnx',
      settings: const SherpaDiarizerSettings(speakers: 2),
    );
    final List<SherpaTurn> turns = await diarizer.diarize(
      join([
        Float32List(16000),
        tone(2, -20),
        Float32List(16000),
        tone(1, -20),
      ]),
    );
    expect(turns.map((t) => t.speaker), [0, 1]);
    expect(turns.first.start, closeTo(1, 0.05));
    expect(turns.last.end, closeTo(5, 0.05));
    expect(const SherpaDiarizerSettings().toMessage()['speakers'], -1);
  });

  group('sound events', () {
    test('a tagger answers the most likely events first', () async {
      final FakeSherpaEngine engine = FakeSherpaEngine();
      final SherpaTagger tagger = await engine.openTagger(
        model: 'model.int8.onnx',
        labels: 'class_labels_indices.csv',
      );
      final List<SherpaEvent> events = await tagger.tag(tone(1, -6), top: 1);
      expect(events.single.name, 'Speech');
      expect(engine.tagged.single.length, 16000);
    });

    test('an engine without tagging refuses it with the reason', () async {
      expect(FakeSherpaEngine(tagsSoundEvents: false).tagsSoundEvents, false);
      await expectLater(
        FakeSherpaEngine(
          tagsSoundEvents: false,
        ).openTagger(model: 'm', labels: 'l'),
        throwsA(
          isA<MediaUnavailable>().having(
            (MediaUnavailable e) => e.detail,
            'detail',
            contains('WebAssembly'),
          ),
        ),
      );
    });

    test('the channel engine reads the backend\'s flat answer', () async {
      final List<Map<String, Object?>> sent = [];
      final SherpaChannelEngine engine = SherpaChannelEngine(
        runsIn: 'test',
        threads: 1,
        stop: () async {},
        send: (String op, Map<String, Object?> args) async {
          sent.add({'op': op, ...args});
          return op == 'tag' ? <Object?>['Music', 0.9, 'Speech', 0.2] : null;
        },
      );
      final SherpaTagger tagger = await engine.openTagger(
        model: 'm',
        labels: 'l',
      );
      final List<SherpaEvent> events = await tagger.tag(Float32List(16));
      expect(events.map((e) => e.name), ['Music', 'Speech']);
      expect(events.first.probability, 0.9);
      expect(sent.map((m) => m['op']), ['openTagger', 'tag']);
      expect(sent.last['top'], 5);
      final SherpaChannelEngine browser = SherpaChannelEngine(
        runsIn: 'web worker',
        threads: 1,
        stop: () async {},
        tagsSoundEvents: false,
        send: (String op, Map<String, Object?> args) async => null,
      );
      await expectLater(
        browser.openTagger(model: 'm', labels: 'l'),
        throwsA(isA<MediaUnavailable>()),
      );
    });
  });

  test(
    'without a registered implementation the engine is unavailable',
    () async {
      final SherpaStarter? saved = SherpaEngine.starter;
      SherpaEngine.starter = null;
      addTearDown(() => SherpaEngine.starter = saved);
      await expectLater(SherpaEngine.start(), throwsA(isA<MediaUnavailable>()));
    },
  );

  test(
    'start answers one engine, and a new one after it is disposed',
    () async {
      final SherpaStarter? saved = SherpaEngine.starter;
      int started = 0;
      SherpaEngine.starter = ({int threads = 2}) async {
        started++;
        return FakeSherpaEngine();
      };
      addTearDown(() => SherpaEngine.starter = saved);
      final SherpaEngine a = await SherpaEngine.start();
      expect(await SherpaEngine.start(), same(a));
      SherpaEngine.forget(a);
      await Future<void>.delayed(Duration.zero);
      final SherpaEngine b = await SherpaEngine.start();
      expect(b, isNot(same(a)));
      expect(started, 2);
      SherpaEngine.forget(b);
    },
  );

  test('the detector\'s model is in the catalogue with its licence', () {
    expect(sileroVad.files.single.path, 'silero_vad.onnx');
    expect(sileroVad.licence, 'MIT');
    expect(ModelLicence.of(sileroVad).toText(), contains('Silero'));
  });
}
