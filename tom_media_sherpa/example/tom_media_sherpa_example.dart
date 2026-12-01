// Speech stretches as an application gets them. The fake engine of
// `testing.dart` stands in for sherpa-onnx here, so the example runs
// anywhere (`dart run example/tom_media_sherpa_example.dart`); in an
// application `SherpaEngine.start()` and `openSpeechStretcher` with Silero
// VAD fetched by the model store take its place, as the README shows and
// `tom_media_transcribe_sherpa`'s example application does on every
// platform.
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:tom_media_sherpa/testing.dart';

/// Six seconds: silence, a quiet sentence, silence, a loud sentence.
Stream<AudioChunk> sound() async* {
  Float32List part(double seconds, double amplitude) => Float32List.fromList([
    for (int i = 0; i < (seconds * 16000).round(); i++)
      amplitude *
          math.sin(2 * math.pi * 220 * i / 16000) *
          (i % 4800 < 3200 ? 1 : 0),
  ]);
  final List<Float32List> parts = [
    part(1, 0),
    part(2, 0.004),
    part(1, 0),
    part(2, 0.4),
  ];
  int at = 0;
  for (final Float32List p in parts) {
    yield AudioChunk(
      format: sherpaFormat,
      samples: p,
      start: sherpaFormat.durationOf(at),
    );
    at += p.length;
  }
}

Future<void> main() async {
  final SherpaEngine engine = FakeSherpaEngine(speechAbove: 0.02);
  for (final bool even in [false, true]) {
    final SpeechStretcher stretcher = SpeechStretcher(
      await engine.openDetector('silero_vad.onnx'),
      evenLevel: even,
    );
    print(even ? 'with the level evened:' : 'as it is:');
    await for (final SpeechStretch s in stretcher.stretches(sound())) {
      print(
        '  speech from ${s.start} to ${s.end}, ${s.samples.length} samples',
      );
    }
  }
  await engine.dispose();
}
