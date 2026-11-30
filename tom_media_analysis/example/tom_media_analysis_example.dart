// Analysis as an application writes it, against the interfaces. The fakes of
// `testing.dart` stand in for `tom_media_analysis_dart` and
// `tom_media_analysis_sherpa`.
import 'dart:typed_data';

import 'package:tom_media_analysis/testing.dart';

/// Four seconds of silence, as an extractor or a recorder would deliver
/// sound.
Stream<AudioChunk> sound() async* {
  for (int second = 0; second < 4; second++) {
    yield AudioChunk(
      format: PcmFormat.speech,
      samples: Float32List(16000),
      start: Duration(seconds: second),
    );
  }
}

Future<void> main() async {
  // The signal's figures, fed chunk by chunk.
  final MediaSignalAnalyzer signal = FakeSignalAnalyzer();
  final AudioAnalysis result = await signal.analyze(
    sound(),
    total: const Duration(seconds: 4),
  );
  print(
    '${result.duration.inSeconds} s, '
    '${result.loudness.integrated} LUFS, peak ${result.peakDbfs} dBFS',
  );

  // Who speaks when, joined with a transcript.
  final MediaSpeakerAnalyzer speakers = FakeSpeakerAnalyzer(
    turns: const [
      SpeakerTurn(
        span: TimeSpan(Duration.zero, Duration(seconds: 2)),
        speaker: 'S1',
      ),
      SpeakerTurn(
        span: TimeSpan(Duration(seconds: 2), Duration(seconds: 4)),
        speaker: 'S2',
      ),
    ],
  );
  const transcript = MediaTranscript(
    segments: [
      TranscriptSegment(
        start: Duration.zero,
        end: Duration(seconds: 2),
        text: 'Good morning.',
      ),
      TranscriptSegment(
        start: Duration(seconds: 2),
        end: Duration(seconds: 4),
        text: 'Morning.',
      ),
    ],
  );
  print(transcript.withSpeakers(await speakers.separate(sound())).toText());

  // An analysis that is not there says so before it is started.
  final MediaSoundEventAnalyzer events = FakeSoundEventAnalyzer(
    capability: const MediaCapability.unavailable(
      'Sound events are not available in a browser.',
    ),
  );
  final can = await events.capabilities();
  print(can.available ? await events.tag(sound()) : can.reason);
}
