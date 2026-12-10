import 'package:flutter_test/flutter_test.dart';
import 'package:tom_media_demo_kit/transcribe.dart';
import 'package:tom_media_transcribe/tom_media_transcribe.dart';

void main() {
  FixtureTranscription measured(Duration elapsed, Duration sound) =>
      FixtureTranscription(
        fixture: SpeechFixture.enClean,
        transcript: const MediaTranscript(
          engine: 'fake',
          language: 'en',
          segments: [],
        ),
        wordErrorRate: 0.1,
        elapsed: elapsed,
        sound: sound,
      );

  test('the real-time factor is the work per second of sound', () {
    final FixtureTranscription t = measured(
      const Duration(seconds: 3),
      const Duration(seconds: 12),
    );
    expect(t.workPerSecond, 0.25);
    expect(t.toReport()['rtf'], 0.25);
  });

  test('a sound of no length counts as a microsecond, without throwing '
      '(in a browser too, where a 64-bit shift is 0)', () {
    expect(
      measured(const Duration(microseconds: 5), Duration.zero).workPerSecond,
      5,
    );
  });
}
