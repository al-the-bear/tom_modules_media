/// The Dart side of the Android transcriber over a mocked channel.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_media_transcribe_android/tom_media_transcribe_android.dart';

const MethodChannel channel = MethodChannel('tom_media_transcribe_android');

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
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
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

  test('the utterances are one segment over the whole sound', () async {
    answer = (MethodCall call) => switch (call.method) {
      'begin' => 0,
      'finish' => {
        'utterances': ['Guten Morgen', 'wie geht es'],
      },
      _ => null,
    };
    final AndroidTranscriber t = AndroidTranscriber(locale: 'de-DE');
    expect(t.description.wordTimes, isFalse);
    expect(t.description.sendsAudio, isFalse);
    final MediaTranscript transcript = await t.transcribe(seconds(4));
    expect(calls.where((c) => c.method == 'append'), hasLength(4));
    expect(transcript.segments.single.text, 'Guten Morgen wie geht es');
    expect(transcript.segments.single.end, const Duration(seconds: 4));
    expect(transcript.language, 'de-DE');
  });

  test('without the on-device pack it is refused with the reason', () async {
    answer = (MethodCall call) => switch (call.method) {
      'capabilities' => {
        'available': false,
        'code': 'unavailable',
        'reason':
            'The on-device speech pack for de-DE is not installed; it can be '
            "downloaded in the system's settings.",
      },
      'begin' => 0,
      'finish' => throw PlatformException(
        code: 'unavailable',
        message: 'The on-device speech pack for de-DE is not installed.',
      ),
      _ => null,
    };
    final AndroidTranscriber t = AndroidTranscriber(locale: 'de-DE');
    final MediaCapability can = await t.capabilities();
    expect(can.available, isFalse);
    expect(can.reason, contains('not installed'));
    await expectLater(
      t.transcribe(seconds(1)),
      throwsA(isA<MediaUnavailable>()),
    );
  });

  test('the system\'s error is passed on', () async {
    answer = (MethodCall call) => switch (call.method) {
      'begin' => 0,
      'finish' => throw PlatformException(
        code: 'failed',
        message: 'client error (5)',
      ),
      _ => null,
    };
    await expectLater(
      AndroidTranscriber().transcribe(seconds(1)),
      throwsA(
        isA<MediaFailed>().having(
          (e) => e.message,
          'message',
          'client error (5)',
        ),
      ),
    );
  });

  test('elsewhere than Android it is unavailable', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect((await AndroidTranscriber().capabilities()).available, isFalse);
    expect(calls, isEmpty);
  });
}
