import 'package:flutter_test/flutter_test.dart';
import 'package:tom_media_demo_kit/tom_media_demo_kit.dart';

void main() {
  test('isDemoMedia takes sound and video by extension, any case', () {
    expect(
      isDemoMedia('tom_media_demo/mac/2026-12-09/120000_take.wav'),
      isTrue,
    );
    expect(isDemoMedia('clip.MOV'), isTrue);
    expect(isDemoMedia('report.md'), isFalse);
    expect(isDemoMedia('transcript.srt'), isFalse);
    expect(isDemoMedia('.wav'), isFalse);
    expect(isDemoMedia('wav'), isFalse);
  });
}
