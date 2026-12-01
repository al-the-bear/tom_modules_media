/// The Dart side of the Apple transcriber over a mocked channel: what it
/// sends, how it reads every utterance, and how it reports refusals.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_media_transcribe_apple/tom_media_transcribe_apple.dart';

const MethodChannel channel = MethodChannel('tom_media_transcribe_apple');

Stream<AudioChunk> seconds(int n) async* {
  for (int i = 0; i < n; i++) {
    yield AudioChunk(
      format: PcmFormat.speech,
      samples: Float32List(16000),
      start: Duration(seconds: i),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final List<MethodCall> calls = [];
  Object? Function(MethodCall call)? answer;

  setUp(() {
    calls.clear();
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall call) async {
          calls.add(call);
          return answer?.call(call);
        });
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    answer = null;
  });

  test('every utterance is a segment with its words, times and '
      'confidence', () async {
    answer = (MethodCall call) => switch (call.method) {
      'begin' => 7,
      'finish' => {
        'utterances': [
          {
            'text': 'Good morning.',
            'words': [
              {'text': 'Good', 'start': 0.5, 'end': 0.8, 'confidence': 0.9},
              {'text': 'morning', 'start': 0.8, 'end': 1.3, 'confidence': 0.7},
            ],
          },
          {'text': '', 'words': <Object?>[]},
          {
            'text': 'Thank you.',
            'words': [
              {'text': 'Thank', 'start': 2.0, 'end': 2.2, 'confidence': 1.0},
              {'text': 'you', 'start': 2.2, 'end': 2.5, 'confidence': 1.0},
            ],
          },
        ],
      },
      _ => null,
    };
    final AppleTranscriber t = AppleTranscriber(locale: 'de-DE');
    expect(t.description.languages, ['de-DE']);
    expect(t.description.wordTimes, isTrue);
    expect(t.description.confidence, isTrue);
    expect(t.description.sendsAudio, isFalse);
    final MediaTranscript transcript = await t.transcribe(seconds(3));
    expect(calls.map((c) => c.method), [
      'begin',
      'append',
      'append',
      'append',
      'finish',
    ]);
    expect(calls[1].arguments['id'], 7);
    expect(calls[1].arguments['samples'], isA<Float32List>());
    expect(calls.last.arguments['locale'], 'de-DE');
    expect(transcript.language, 'de-DE');
    expect(transcript.segments, hasLength(2));
    final TranscriptSegment first = transcript.segments.first;
    expect(first.text, 'Good morning.');
    expect(first.start, const Duration(milliseconds: 500));
    expect(first.end, const Duration(milliseconds: 1300));
    expect(first.confidence, closeTo(0.8, 1e-9));
    expect(first.words.last.end, const Duration(milliseconds: 1300));
  });

  test('a refusal says the system\'s reason, typed', () async {
    answer = (MethodCall call) => switch (call.method) {
      'begin' => 1,
      'finish' => throw PlatformException(
        code: 'unavailable',
        message: 'The speech recognizer for de-DE does not run on this device.',
        details: "recognition on Apple's servers is not used",
      ),
      'capabilities' => {
        'available': false,
        'code': 'permissionRefused',
        'reason': 'Speech recognition is not allowed for this application.',
      },
      _ => null,
    };
    final AppleTranscriber t = AppleTranscriber(locale: 'de-DE');
    final MediaCapability can = await t.capabilities();
    expect(can.available, isFalse);
    expect(can.code, MediaErrorCode.permissionRefused);
    await expectLater(
      t.transcribe(seconds(1)),
      throwsA(
        isA<MediaUnavailable>().having(
          (e) => e.message,
          'message',
          contains('does not run on this device'),
        ),
      ),
    );
  });

  test('another language is refused before any sound is sent', () async {
    final AppleTranscriber t = AppleTranscriber(locale: 'en-US');
    expect(t.description.understands('en-GB'), isTrue);
    await expectLater(
      t.transcribe(seconds(1), language: 'de'),
      throwsA(isA<MediaUnsupported>()),
    );
    expect(calls, isEmpty);
  });

  test('cancelling while reading aborts and drops the file', () async {
    answer = (MethodCall call) => call.method == 'begin' ? 3 : null;
    final TomCancellationSource cancel = TomCancellationSource();
    final AppleTranscriber t = AppleTranscriber();
    Stream<AudioChunk> sound() async* {
      yield* seconds(1);
      cancel.cancel('stop');
      yield* seconds(1);
    }

    await expectLater(
      t.transcribe(sound(), cancel: cancel.token),
      throwsA(isA<TomOperationCancelled>()),
    );
    expect(calls.last.method, 'abort');
    expect(calls.last.arguments['id'], 3);
  });

  test('elsewhere than macOS and iOS it is unavailable', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final MediaCapability can = await AppleTranscriber().capabilities();
    expect(can.available, isFalse);
    expect(calls, isEmpty);
  });
}
