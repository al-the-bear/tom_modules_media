/// The transcriber over the fake engine: segments, words, languages,
/// labels, progress and cancellation; and the catalogue.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_media_sherpa/testing.dart';
import 'package:tom_media_transcribe_sherpa/tom_media_transcribe_sherpa.dart';

Float32List tone(double seconds) => Float32List.fromList([
  for (int i = 0; i < (seconds * 16000).round(); i++)
    0.3 * math.sin(2 * math.pi * 300 * i / 16000),
]);

Stream<AudioChunk> sound(List<double> parts) async* {
  // Alternating silence and speech, in seconds.
  int at = 0;
  for (int i = 0; i < parts.length; i++) {
    final Float32List s = i.isEven
        ? Float32List((parts[i] * 16000).round())
        : tone(parts[i]);
    for (int from = 0; from < s.length; from += 8000) {
      final Float32List piece = Float32List.sublistView(
        s,
        from,
        math.min(s.length, from + 8000),
      );
      yield AudioChunk(
        format: sherpaFormat,
        samples: piece,
        start: sherpaFormat.durationOf(at),
      );
      at += piece.length;
    }
  }
}

LocalModel local(MediaModel model) => LocalModel.folder(model, '/m');

void main() {
  final LocalModel vad = local(sileroVad);

  test('Parakeet: segments at the stretches, words with their times', () async {
    final FakeSherpaEngine engine = FakeSherpaEngine(
      recognize: (m, s) => const SherpaRecognition(
        text: 'Hello world.',
        tokens: ['▁Hel', 'lo', '▁world', '.'],
        times: [0.3, 0.5, 0.8, 1.2],
      ),
    );
    final SherpaTranscriber t = await SherpaTranscriber.open(
      local(SherpaSpeechModels.parakeetV3),
      vad: vad,
      engine: engine,
    );
    expect(t.description.wordTimes, isTrue);
    expect(t.description.detectsLanguage, isFalse);
    expect(t.description.sendsAudio, isFalse);
    expect(t.description.understands('de-AT'), isTrue);
    expect(t.description.understands('ja'), isFalse);
    final MediaTranscript transcript = await t.transcribe(
      sound([1, 2, 1, 1.5, 1]),
      language: 'en',
    );
    expect(transcript.engine, 'sherpa-onnx parakeet-v3');
    expect(transcript.language, 'en');
    expect(transcript.segments, hasLength(2));
    final TranscriptSegment first = transcript.segments.first;
    expect(first.start.inMilliseconds, closeTo(750, 40));
    expect(first.end.inMilliseconds, closeTo(3250, 40));
    expect(first.words.map((w) => w.text), ['Hello', 'world.']);
    expect(
      first.words.first.start - first.start,
      const Duration(milliseconds: 300),
    );
    expect(
      first.words.first.end,
      first.start + const Duration(milliseconds: 800),
    );
    expect(first.words.last.end, isNull);
    await t.dispose();
  });

  test(
    'Whisper: the language detected, or the one given; no word times',
    () async {
      final FakeSherpaEngine engine = FakeSherpaEngine(
        recognize: (m, s) => SherpaRecognition(
          text: 'Guten Tag.',
          language: m.language.isEmpty ? 'de' : m.language,
        ),
      );
      final SherpaTranscriber t = await SherpaTranscriber.open(
        local(SherpaSpeechModels.whisperBase),
        vad: vad,
        engine: engine,
      );
      expect(t.description.detectsLanguage, isTrue);
      expect(t.description.languages, isNull);
      expect(t.description.wordTimes, isFalse);
      final MediaTranscript detected = await t.transcribe(sound([1, 1, 1]));
      expect(detected.language, 'de');
      expect(detected.segments.single.words, isEmpty);
      final MediaTranscript given = await t.transcribe(
        sound([1, 1, 1]),
        language: 'fr-CA',
      );
      expect(given.language, 'fr');
      expect(engine.languages, ['', 'fr']);
    },
  );

  test('Whisper\'s labels for stretches without words are dropped', () async {
    final List<String> answers = ['(static)', 'Real words.', '[BLANK_AUDIO]'];
    int i = 0;
    final SherpaTranscriber t = await SherpaTranscriber.open(
      local(SherpaSpeechModels.whisperSmall),
      vad: vad,
      engine: FakeSherpaEngine(
        recognize: (m, s) => SherpaRecognition(text: answers[i++]),
      ),
    );
    final MediaTranscript transcript = await t.transcribe(
      sound([1, 1, 1, 1, 1, 1, 1]),
    );
    expect(transcript.segments.map((s) => s.text), ['Real words.']);
  });

  test('a language Parakeet lacks is refused before anything runs', () async {
    final FakeSherpaEngine engine = FakeSherpaEngine();
    final SherpaTranscriber t = await SherpaTranscriber.open(
      local(SherpaSpeechModels.parakeetV3),
      vad: vad,
      engine: engine,
    );
    await expectLater(
      t.transcribe(sound([1, 1, 1]), language: 'ja'),
      throwsA(isA<MediaUnsupported>()),
    );
    expect(engine.recognized, isEmpty);
  });

  test('progress is told, and cancelling stops the transcript', () async {
    final TomCancellationSource cancel = TomCancellationSource();
    final SherpaTranscriber t = await SherpaTranscriber.open(
      local(SherpaSpeechModels.parakeetV3),
      vad: vad,
      engine: FakeSherpaEngine(),
    );
    final List<MediaProgress> told = [];
    await expectLater(
      t.transcribe(
        sound([1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1]),
        cancel: cancel.token,
        onProgress: (MediaProgress p) {
          told.add(p);
          if (told.length == 2) cancel.cancel('enough');
        },
      ),
      throwsA(isA<TomOperationCancelled>()),
    );
    expect(told.length, 2);
    expect(told.last.done, greaterThan(Duration.zero));
    // The transcriber is free for the next call.
    final MediaTranscript next = await t.transcribe(sound([1, 1, 1]));
    expect(next.segments, hasLength(1));
  });

  test('two transcripts at once run one after the other', () async {
    final SherpaTranscriber t = await SherpaTranscriber.open(
      local(SherpaSpeechModels.whisperBase),
      vad: vad,
      engine: FakeSherpaEngine(
        recognize: (m, s) => SherpaRecognition(text: 'in ${m.language}'),
      ),
    );
    final List<MediaTranscript> both = await Future.wait([
      t.transcribe(sound([1, 1, 1]), language: 'de'),
      t.transcribe(sound([1, 1, 1]), language: 'en'),
    ]);
    expect(both[0].segments.single.text, 'in de');
    expect(both[1].segments.single.text, 'in en');
  });

  test('capabilities say why a model cannot load', () async {
    final SherpaTranscriber failing = SherpaTranscriber(
      local(SherpaSpeechModels.parakeetV3),
      vad: vad,
      engine: FakeSherpaEngine(
        failOpen: const MediaFailed('parakeet-v3 cannot be loaded.'),
      ),
    );
    final MediaCapability can = await failing.capabilities();
    expect(can.available, isFalse);
    expect(can.reason, contains('cannot be loaded'));

    final SherpaTranscriber notSpeech = SherpaTranscriber(
      local(sileroVad),
      vad: vad,
      engine: FakeSherpaEngine(),
    );
    expect((await notSpeech.capabilities()).available, isFalse);

    final SherpaTranscriber ok = SherpaTranscriber(
      local(SherpaSpeechModels.whisperBase),
      vad: vad,
      engine: FakeSherpaEngine(),
    );
    expect((await ok.capabilities()).available, isTrue);
    await ok.dispose();
    expect((await ok.capabilities()).available, isFalse);
  });

  group('the catalogue', () {
    test('every model names the release files, their members and licence', () {
      for (final MediaModel m in SherpaSpeechModels.all) {
        expect(m.baseUrl.toString(), contains('k2-fsa/sherpa-onnx/releases'));
        expect(m.downloads.single.isArchive, isTrue);
        for (final f in m.files) {
          expect(f.member, startsWith('sherpa-onnx-'));
          expect(f.sha256, matches(RegExp(r'^[0-9a-f]{64}$')));
        }
        expect(SherpaSpeechModels.recognizerOf(local(m)), isNotNull);
        expect(ModelLicence.of(m).toText(), contains(m.licence));
      }
      expect(SherpaSpeechModels.parakeetV3.licence, 'CC-BY-4.0');
      expect(SherpaSpeechModels.parakeetV3.attribution, contains('NVIDIA'));
      expect(SherpaSpeechModels.parakeetLanguages, hasLength(25));
    });

    test('the sizes on disk are the design\'s', () {
      int mb(MediaModel m) => (m.size / 1e6).round();
      expect(mb(SherpaSpeechModels.whisperBase), 161);
      expect(mb(SherpaSpeechModels.whisperSmall), 375);
      expect(mb(SherpaSpeechModels.parakeetV3), 671);
    });

    test('a model is opened from its files', () {
      final SherpaRecognizerModel w = SherpaSpeechModels.recognizerOf(
        local(SherpaSpeechModels.whisperSmall),
      )!;
      expect(w.encoder, '/m/small-encoder.int8.onnx');
      expect(w.tokens, '/m/small-tokens.txt');
      final SherpaRecognizerModel p = SherpaSpeechModels.recognizerOf(
        local(SherpaSpeechModels.parakeetV3),
      )!;
      expect(p.kind, SherpaModelKind.nemoTransducer);
      expect(p.joiner, '/m/joiner.int8.onnx');
    });
  });

  test('wordsOf skips control tokens and needs a time per token', () {
    expect(wordsOf(['a'], [], Duration.zero), isEmpty);
    final List<TranscriptWord> words = wordsOf(
      ['<|en|>', ' The', ' cat', 's', '.'],
      [0, 0.1, 0.4, 0.6, 0.7],
      const Duration(seconds: 10),
    );
    expect(words.map((w) => w.text), ['The', 'cats.']);
    expect(words.first.start, const Duration(seconds: 10, milliseconds: 100));
  });
}
