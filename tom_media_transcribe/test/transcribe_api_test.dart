/// The transcript API through its fake: the engine's description and the
/// transcriber's contract.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:tom_media_transcribe/testing.dart';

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
  group('an engine description', () {
    const parakeet = TranscriberDescription(
      engine: 'sherpa-onnx parakeet-v3',
      inputFormat: PcmFormat.speech,
      languages: ['en', 'de', 'fr'],
      wordTimes: true,
    );

    test('round-trips through JSON text', () {
      const whisper = TranscriberDescription(
        engine: 'sherpa-onnx whisper-base',
        inputFormat: PcmFormat.speech,
        detectsLanguage: true,
      );
      for (final description in [parakeet, whisper]) {
        final back = TranscriberDescription.fromJson(
          (jsonDecode(jsonEncode(description.toJson())) as Map).cast(),
        );
        expect(back, description);
        expect(back.hashCode, description.hashCode);
      }
      expect(parakeet == whisper, isFalse);
      expect(whisper.languages, isNull);
    });

    test('says by default that the sound stays on the device', () {
      expect(parakeet.sendsAudio, isFalse);
      expect(parakeet.toJson()['sendsAudio'], isFalse);
      const cloud = TranscriberDescription(
        engine: 'some service',
        inputFormat: PcmFormat.speech,
        sendsAudio: true,
      );
      expect(cloud.sendsAudio, isTrue);
      expect(cloud == parakeet, isFalse);
    });

    test('understands a language by its primary subtag', () {
      expect(parakeet.understands('de'), isTrue);
      expect(parakeet.understands('de-AT'), isTrue);
      expect(parakeet.understands('EN_us'), isTrue);
      expect(parakeet.understands('ja'), isFalse);
      const any = TranscriberDescription(
        engine: 'whisper',
        inputFormat: PcmFormat.speech,
      );
      expect(any.understands('ja'), isTrue);
    });

    test('names what is wrong in its JSON', () {
      final json = parakeet.toJson();
      expect(
        () => TranscriberDescription.fromJson({...json}..remove('engine')),
        throwsA(
          isA<MediaJsonException>().having(
            (e) => e.message,
            'message',
            'missing "engine"',
          ),
        ),
      );
      expect(
        () => TranscriberDescription.fromJson({...json, 'wordTimes': 'yes'}),
        throwsA(isA<MediaJsonException>()),
      );
      expect(
        () => TranscriberDescription.fromJson({
          ...json,
          'languages': ['en', 7],
        }),
        throwsA(isA<MediaJsonException>()),
      );
    });
  });

  group('the fake transcriber', () {
    test('hears the sound to its end and answers its transcript', () async {
      final MediaTranscriber transcriber = FakeTranscriber();
      expect((await transcriber.capabilities()).available, isTrue);
      final progress = <Duration>[];
      final transcript = await transcriber.transcribe(
        sound(3),
        onProgress: (p) => progress.add(p.done),
      );
      expect(transcript.toText(), 'Hello.\n');
      expect(progress, const [
        Duration(seconds: 1),
        Duration(seconds: 2),
        Duration(seconds: 3),
      ]);
      final fake = transcriber as FakeTranscriber;
      expect(fake.heard, const [Duration(seconds: 3)]);
      expect(fake.languages, [null]);
    });

    test('answers from what it heard when scripted to', () async {
      final transcriber = FakeTranscriber(
        answer: (heard, language) => MediaTranscript(
          language: language,
          segments: [
            TranscriptSegment(
              start: Duration.zero,
              end: heard,
              text: '${heard.inSeconds} s',
            ),
          ],
        ),
      );
      final transcript = await transcriber.transcribe(sound(2), language: 'de');
      expect(transcript.language, 'de');
      expect(transcript.segments.single.text, '2 s');
      expect(transcript.duration, const Duration(seconds: 2));
    });

    test('refuses a language its description does not name', () async {
      final transcriber = FakeTranscriber(
        description: const TranscriberDescription(
          engine: 'fake',
          inputFormat: PcmFormat.speech,
          languages: ['en'],
        ),
      );
      await expectLater(
        transcriber.transcribe(sound(1), language: 'de'),
        throwsA(isA<MediaUnsupported>()),
      );
      expect(transcriber.heard, isEmpty);
    });

    test('refuses sound that is not in its input format', () async {
      final transcriber = FakeTranscriber();
      await expectLater(
        transcriber.transcribe(
          sound(1, format: const PcmFormat(sampleRate: 48000, channels: 2)),
        ),
        throwsA(isA<MediaFailed>()),
      );
    });

    test('an unavailable engine says why and transcribes nothing', () async {
      final transcriber = FakeTranscriber(
        capability: const MediaCapability.unavailable(
          'Dictation is switched off.',
          code: MediaErrorCode.permissionRefused,
        ),
      );
      expect((await transcriber.capabilities()).reason, contains('Dictation'));
      await expectLater(
        transcriber.transcribe(sound(1)),
        throwsA(isA<MediaPermissionRefused>()),
      );
    });

    test('cancelling ends the transcript with the cancellation', () async {
      final transcriber = FakeTranscriber();
      final cancel = TomCancellationSource();
      int heard = 0;
      await expectLater(
        transcriber.transcribe(
          sound(10),
          cancel: cancel.token,
          onProgress: (_) {
            if (++heard == 2) {
              cancel.cancel('user');
            }
          },
        ),
        throwsA(isA<TomOperationCancelled>()),
      );
      expect(heard, 2);
      expect(transcriber.heard, isEmpty);
      await expectLater(
        transcriber.capabilities(cancel: cancel.token),
        throwsA(isA<TomOperationCancelled>()),
      );
      await transcriber.dispose();
      expect(transcriber.disposed, isTrue);
    });
  });
}
