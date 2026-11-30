/// A transcript: its JSON, its exports and its join with speaker turns.
library;

import 'dart:convert';

import 'package:test/test.dart';
import 'package:tom_media_model/tom_media_model.dart';

Duration ms(int value) => Duration(milliseconds: value);

void main() {
  final transcript = MediaTranscript(
    engine: 'sherpa-onnx parakeet-v3',
    language: 'en',
    segments: [
      TranscriptSegment(
        start: ms(652),
        end: ms(2826),
        text: ' It is nine o\'clock. ',
        confidence: 0.93,
        words: [
          TranscriptWord(
            text: 'It',
            start: ms(652),
            end: ms(800),
            confidence: 0.9,
          ),
          TranscriptWord(text: 'is', start: ms(810)),
        ],
      ),
      TranscriptSegment(
        start: ms(2956),
        end: ms(6442),
        text: 'Shall we start?',
      ),
      TranscriptSegment(
        start: ms(3661001),
        end: ms(3662500),
        text: 'An hour later.',
      ),
    ],
  );

  test('a transcript round-trips through JSON text with words and '
      'speakers', () {
    final withSpeakers = transcript.withSpeakers([
      SpeakerTurn(span: TimeSpan(ms(0), ms(3000)), speaker: 'S1'),
    ]);
    for (final value in [transcript, withSpeakers]) {
      final back = MediaTranscript.fromJson(
        (jsonDecode(jsonEncode(value.toJson())) as Map).cast(),
      );
      expect(back, value);
      expect(back.segments.first.words, value.segments.first.words);
    }
    expect(transcript.segments[1].toJson().containsKey('words'), isFalse);
  });

  test('an empty transcript has no duration and exports nothing but a '
      'header', () {
    const empty = MediaTranscript(segments: []);
    expect(empty.duration, Duration.zero);
    expect(empty.toText(), '');
    expect(empty.toSrt(), '');
    expect(empty.toWebVtt(), 'WEBVTT\n');
    expect(MediaTranscript.fromJson(empty.toJson()), empty);
    expect(MediaTranscript.fromJson(const {}), empty);
  });

  test('the duration is where the last segment ends', () {
    expect(transcript.duration, ms(3662500));
  });

  test('SRT numbers its cues and writes times with a comma', () {
    expect(
      transcript.toSrt(),
      '1\n'
      '00:00:00,652 --> 00:00:02,826\n'
      'It is nine o\'clock.\n'
      '\n'
      '2\n'
      '00:00:02,956 --> 00:00:06,442\n'
      'Shall we start?\n'
      '\n'
      '3\n'
      '01:01:01,001 --> 01:01:02,500\n'
      'An hour later.\n',
    );
  });

  test('WebVTT has its header and writes times with a dot', () {
    expect(
      transcript.toWebVtt(),
      'WEBVTT\n'
      '\n'
      '00:00:00.652 --> 00:00:02.826\n'
      'It is nine o\'clock.\n'
      '\n'
      '00:00:02.956 --> 00:00:06.442\n'
      'Shall we start?\n'
      '\n'
      '01:01:01.001 --> 01:01:02.500\n'
      'An hour later.\n',
    );
  });

  test('plain text is a segment a line', () {
    expect(
      transcript.toText(),
      'It is nine o\'clock.\nShall we start?\nAn hour later.\n',
    );
  });

  group('joined with speaker turns', () {
    final turns = [
      SpeakerTurn(span: TimeSpan(ms(0), ms(2900)), speaker: 'S1'),
      SpeakerTurn(span: TimeSpan(ms(2900), ms(3500)), speaker: 'S1'),
      SpeakerTurn(span: TimeSpan(ms(3500), ms(7000)), speaker: 'S2'),
    ];

    test('each segment takes the speaker it overlaps longest', () {
      final joined = transcript.withSpeakers(turns);
      expect(joined.segments.map((s) => s.speaker), ['S1', 'S2', null]);
      expect(joined.hasSpeakers, isTrue);
      expect(transcript.hasSpeakers, isFalse);
      expect(joined.language, 'en');
      expect(joined.engine, transcript.engine);
      expect(joined.segments.first.words, transcript.segments.first.words);
    });

    test('several turns of one speaker count together', () {
      final joined =
          MediaTranscript(
            segments: [
              TranscriptSegment(start: ms(0), end: ms(1000), text: 'x'),
            ],
          ).withSpeakers([
            SpeakerTurn(span: TimeSpan(ms(0), ms(300)), speaker: 'A'),
            SpeakerTurn(span: TimeSpan(ms(300), ms(700)), speaker: 'B'),
            SpeakerTurn(span: TimeSpan(ms(700), ms(1000)), speaker: 'A'),
          ]);
      expect(joined.segments.single.speaker, 'A');
    });

    test('a segment no turn overlaps keeps the speaker it had', () {
      final known = MediaTranscript(
        segments: [
          TranscriptSegment(
            start: ms(9000),
            end: ms(9500),
            text: 'x',
            speaker: 'Anna',
          ),
        ],
      );
      expect(known.withSpeakers(turns).segments.single.speaker, 'Anna');
    });

    test('the exports name the speaker', () {
      final joined = transcript.withSpeakers(turns);
      expect(
        joined.toText(),
        'S1: It is nine o\'clock.\nS2: Shall we start?\nAn hour later.\n',
      );
      expect(joined.toSrt(), contains('\nS1: It is nine o\'clock.\n'));
      expect(joined.toWebVtt(), contains('\n<v S2>Shall we start?\n'));
    });

    test('plain text names a speaker once while he goes on', () {
      final text = MediaTranscript(
        segments: [
          TranscriptSegment(start: ms(0), end: ms(1), text: 'a', speaker: 'S1'),
          TranscriptSegment(start: ms(1), end: ms(2), text: 'b', speaker: 'S1'),
          TranscriptSegment(start: ms(2), end: ms(3), text: 'c', speaker: 'S2'),
        ],
      ).toText();
      expect(text, 'S1: a\nb\nS2: c\n');
    });
  });

  test('a cue cannot be broken by its text', () {
    final tricky = MediaTranscript(
      segments: [
        TranscriptSegment(
          start: ms(0),
          end: ms(1000),
          text: 'one\r\n\r\ntwo --> <b>three</b> & four',
        ),
      ],
    );
    expect(
      tricky.toSrt(),
      '1\n00:00:00,000 --> 00:00:01,000\none\ntwo -> <b>three</b> & four\n',
    );
    expect(
      tricky.toWebVtt(),
      'WEBVTT\n\n00:00:00.000 --> 00:00:01.000\n'
      'one\ntwo -&gt; &lt;b&gt;three&lt;/b&gt; &amp; four\n',
    );
  });

  test('a segment round-trips and prints with its speaker', () {
    final segment = TranscriptSegment(
      start: ms(100),
      end: ms(200),
      text: 'Hello',
      speaker: 'S1',
    );
    expect(TranscriptSegment.fromJson(segment.toJson()), segment);
    expect(segment.span, TimeSpan(ms(100), ms(200)));
    expect(segment.toString(), contains('S1: Hello'));
    expect(segment.withSpeaker(null).speaker, isNull);
  });
}
