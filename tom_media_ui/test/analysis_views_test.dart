/// The waveform and the spectrogram, pumped and painted.
library;

import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_media_ui/tom_media_ui.dart';

Widget host(Widget child, {double width = 400, double height = 120}) =>
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(width: width, height: height, child: child),
        ),
      ),
    );

/// [n] buckets of a sound [seconds] long, louder towards the end.
Waveform rising(int n, int seconds) => Waveform(
  min: Float32List.fromList([for (int i = 0; i < n; i++) -i / n]),
  max: Float32List.fromList([for (int i = 0; i < n; i++) i / n]),
  duration: Duration(seconds: seconds),
);

Spectrogram spectrogram(int columns, int bands) => Spectrogram(
  columns: [
    for (int c = 0; c < columns; c++)
      Float32List.fromList([for (int b = 0; b < bands; b++) -100.0 + b]),
  ],
  bands: bands,
  minHz: 50,
  maxHz: 8000,
  duration: const Duration(seconds: 10),
);

void main() {
  group('MediaWaveformView', () {
    testWidgets('a tap reports the time under it', (tester) async {
      final List<Duration> seeks = [];
      await tester.pumpWidget(
        host(MediaWaveformView(waveform: rising(1000, 60), onSeek: seeks.add)),
      );
      final Rect box = tester.getRect(find.byType(MediaWaveformView));
      await tester.tapAt(box.centerLeft + Offset(box.width / 4, 0));
      expect(seeks.single, const Duration(seconds: 15));
    });

    testWidgets('a drag reports each time it passes', (tester) async {
      final List<Duration> seeks = [];
      await tester.pumpWidget(
        host(MediaWaveformView(waveform: rising(10, 10), onSeek: seeks.add)),
      );
      final Rect box = tester.getRect(find.byType(MediaWaveformView));
      await tester.dragFrom(
        box.centerLeft + const Offset(40, 0),
        const Offset(200, 0),
      );
      expect(seeks, isNotEmpty);
      expect(seeks.last, greaterThan(const Duration(seconds: 5)));
    });

    testWidgets('timeAt is clamped to the sound', (tester) async {
      final MediaWaveformView view = MediaWaveformView(waveform: rising(4, 8));
      expect(view.timeAt(-5, 100), Duration.zero);
      expect(view.timeAt(50, 100), const Duration(seconds: 4));
      expect(view.timeAt(500, 100), const Duration(seconds: 8));
      expect(view.timeAt(10, 0), Duration.zero);
    });

    testWidgets('paints any number of buckets and every mark', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      for (final int n in [0, 3, 400, 5000]) {
        await tester.pumpWidget(
          host(
            MediaWaveformView(
              waveform: rising(n, 30),
              speech: const [
                TimeSpan(Duration(seconds: 1), Duration(seconds: 9)),
              ],
              speakers: const [
                SpeakerTurn(
                  span: TimeSpan(Duration(seconds: 1), Duration(seconds: 4)),
                  speaker: 'S1',
                ),
                SpeakerTurn(
                  span: TimeSpan(Duration(seconds: 5), Duration(seconds: 9)),
                  speaker: 'S2',
                ),
              ],
              position: const Duration(seconds: 12),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
      }
      expect(
        tester.getSemantics(find.bySemanticsLabel('Waveform')).value,
        '12 of 30 s',
      );
      handle.dispose();
    });

    testWidgets('takes its height where the parent leaves it open', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(
              children: [
                MediaWaveformView(waveform: rising(10, 1), height: 77),
              ],
            ),
          ),
        ),
      );
      expect(tester.getSize(find.byType(CustomPaint).last).height, 77);
    });
  });

  group('MediaSpectrogramView', () {
    test('the colour scale runs from dark to bright', () {
      final Color quiet = MediaSpectrogramView.colorFor(-200, -100, -20);
      final Color loud = MediaSpectrogramView.colorFor(0, -100, -20);
      expect(quiet, MediaSpectrogramView.colorFor(-100, -100, -20));
      expect(loud, MediaSpectrogramView.colorFor(-20, -100, -20));
      double luminance(Color c) => c.computeLuminance();
      double last = -1;
      for (double db = -100; db <= -20; db += 10) {
        final double l = luminance(
          MediaSpectrogramView.colorFor(db, -100, -20),
        );
        expect(l, greaterThan(last));
        last = l;
      }
    });

    testWidgets('paints more columns than pixels and fewer', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      for (final int columns in [0, 1, 50, 3000]) {
        await tester.pumpWidget(
          host(
            MediaSpectrogramView(
              spectrogram: spectrogram(columns, 64),
              position: const Duration(seconds: 3),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
      }
      expect(
        tester.getSemantics(find.bySemanticsLabel('Spectrogram')).value,
        '50 to 8000 Hz over 10 s',
      );
      handle.dispose();
    });

    testWidgets('a tap reports the time under it', (tester) async {
      final List<Duration> seeks = [];
      await tester.pumpWidget(
        host(
          MediaSpectrogramView(
            spectrogram: spectrogram(100, 8),
            onSeek: seeks.add,
          ),
        ),
      );
      final Rect box = tester.getRect(find.byType(MediaSpectrogramView));
      await tester.tapAt(box.center);
      expect(seeks.single, const Duration(seconds: 5));
    });
  });
}
