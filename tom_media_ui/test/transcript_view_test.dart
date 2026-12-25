/// The transcript view, pumped.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_media_ui/tom_media_ui.dart';

Widget host(Widget child) => MaterialApp(
  home: Scaffold(body: SizedBox(width: 500, height: 600, child: child)),
);

const Duration s1 = Duration(seconds: 1);

final MediaTranscript transcript = MediaTranscript(
  segments: [
    const TranscriptSegment(
      start: Duration(milliseconds: 1200),
      end: Duration(seconds: 4),
      text: 'Good morning everyone.',
      speaker: 'A',
      words: [
        TranscriptWord(text: 'Good', start: Duration(milliseconds: 1300)),
        TranscriptWord(text: 'morning', start: Duration(milliseconds: 1700)),
        TranscriptWord(text: 'everyone.', start: Duration(milliseconds: 2400)),
      ],
    ),
    const TranscriptSegment(
      start: Duration(seconds: 65),
      end: Duration(seconds: 68),
      text: 'Thank you.',
      speaker: 'B',
    ),
  ],
);

void main() {
  testWidgets('every segment with its time, speaker and text', (tester) async {
    await tester.pumpWidget(host(MediaTranscriptView(transcript: transcript)));
    expect(find.text('0:01'), findsOneWidget);
    expect(find.text('1:05'), findsOneWidget);
    expect(find.text('A'), findsOneWidget);
    expect(find.text('B'), findsOneWidget);
    expect(find.text('Good morning everyone.'), findsOneWidget);
    expect(find.text('Thank you.'), findsOneWidget);
  });

  testWidgets('a tap on a segment reports its start, on a word the word\'s', (
    tester,
  ) async {
    final List<Duration> seeks = [];
    await tester.pumpWidget(
      host(MediaTranscriptView(transcript: transcript, onSeek: seeks.add)),
    );
    // With word times the segment's words are separate.
    expect(find.text('Good morning everyone.'), findsNothing);
    await tester.tap(find.text('morning'));
    await tester.tap(find.text('Thank you.'));
    await tester.tap(find.text('0:01'));
    expect(seeks, [
      const Duration(milliseconds: 1700),
      const Duration(seconds: 65),
      const Duration(milliseconds: 1200),
    ]);
  });

  testWidgets('the segment at the position is marked; speakers are named '
      'as the application wants', (tester) async {
    await tester.pumpWidget(
      host(
        MediaTranscriptView(
          transcript: transcript,
          position: const Duration(seconds: 66),
          speakerName: (String s) => 'Speaker $s',
        ),
      ),
    );
    expect(find.text('Speaker B'), findsOneWidget);
    final Iterable<Material> marked = tester
        .widgetList<Material>(find.byType(Material))
        .where(
          (Material m) =>
              m.color != Colors.transparent &&
              m.type == MaterialType.canvas &&
              m.color != null &&
              m.color!.a > 0 &&
              m.child is InkWell,
        );
    expect(marked, hasLength(1));
  });

  testWidgets('an empty transcript says so', (tester) async {
    await tester.pumpWidget(
      host(
        MediaTranscriptView(
          transcript: const MediaTranscript(segments: []),
          emptyText: 'Nichts gesagt.',
        ),
      ),
    );
    expect(find.text('Nichts gesagt.'), findsOneWidget);
  });

  test('clock gives minutes, and hours past an hour', () {
    expect(MediaTranscriptView.clock(const Duration(seconds: 59)), '0:59');
    expect(MediaTranscriptView.clock(const Duration(seconds: 3725)), '1:02:05');
    expect(MediaTranscriptView.clock(s1 * 600), '10:00');
  });
}
