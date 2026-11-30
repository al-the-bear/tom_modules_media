// A transcript joined with speaker turns and exported as subtitles, and a
// capability that says why it is not there.
import 'dart:convert';

import 'package:tom_media_model/tom_media_model.dart';

void main() {
  const transcript = MediaTranscript(
    engine: 'example',
    language: 'en',
    segments: [
      TranscriptSegment(
        start: Duration(milliseconds: 400),
        end: Duration(milliseconds: 2100),
        text: 'Good morning.',
      ),
      TranscriptSegment(
        start: Duration(milliseconds: 2600),
        end: Duration(seconds: 5),
        text: 'Morning. Shall we start?',
      ),
    ],
  );
  const turns = [
    SpeakerTurn(
      span: TimeSpan(Duration.zero, Duration(milliseconds: 2300)),
      speaker: 'S1',
    ),
    SpeakerTurn(
      span: TimeSpan(Duration(milliseconds: 2300), Duration(seconds: 5)),
      speaker: 'S2',
    ),
  ];

  final withSpeakers = transcript.withSpeakers(turns);
  print(withSpeakers.toText());
  print(withSpeakers.toSrt());
  print(withSpeakers.toWebVtt());

  // Every value has a JSON form that reads back equal.
  final text = jsonEncode(withSpeakers.toJson());
  final back = MediaTranscript.fromJson(
    (jsonDecode(text) as Map).cast<String, Object?>(),
  );
  print('JSON round trip: ${back == withSpeakers}');

  // An implementation answers a capability before anything is started.
  const soundEvents = MediaCapability.unavailable(
    'Sound events are not available in a browser.',
  );
  print('sound events: $soundEvents');
  try {
    soundEvents.ensure();
  } on MediaUnavailable catch (error) {
    print('a call made anyway fails with: ${error.message}');
  }
}
