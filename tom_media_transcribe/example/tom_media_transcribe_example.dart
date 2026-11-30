// A transcript as an application gets it, against the interface. The fake of
// `testing.dart` stands in for an engine such as
// `tom_media_transcribe_sherpa`.
import 'dart:typed_data';

import 'package:tom_media_transcribe/testing.dart';

/// Three seconds of silence in the engine's format, as an extractor or a
/// recorder would deliver sound.
Stream<AudioChunk> sound(PcmFormat format) async* {
  for (int second = 0; second < 3; second++) {
    yield AudioChunk(
      format: format,
      samples: Float32List(format.sampleRate * format.channels),
      start: Duration(seconds: second),
    );
  }
}

Future<void> main() async {
  final MediaTranscriber transcriber = FakeTranscriber();

  // Read before the engine is used: what it is and where the sound goes.
  final about = transcriber.description;
  print(
    '${about.engine}: word times ${about.wordTimes}, '
    'sends audio ${about.sendsAudio}',
  );

  final can = await transcriber.capabilities();
  if (!can.available) {
    print('Cannot transcribe: ${can.reason}');
    return;
  }

  final MediaTranscript transcript = await transcriber.transcribe(
    sound(about.inputFormat),
    language: 'en',
    onProgress: (p) => print('heard ${p.done.inSeconds} s'),
  );
  print(transcript.toSrt());
  await transcriber.dispose();
}
