// Tempo and key: how they read, how the check holds a fixture to them, and
// that the Analyse page and the whole chain's analysis show them.

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_media_analysis/testing.dart';
import 'package:tom_media_demo_kit/analysis.dart';
import 'package:tom_media_demo_kit/chain.dart';
import 'package:tom_media_extract/testing.dart';

const MusicAnalysis cMajor = MusicAnalysis(
  duration: Duration(seconds: 30),
  tempo: MusicTempo(bpm: 120, alternative: 60, confidence: 0.8),
  key: MusicKeyEstimate(
    key: MusicKey(0, MusicMode.major),
    alternative: MusicKey(9, MusicMode.minor),
    confidence: 0.42,
  ),
);

const MusicAnalysis none = MusicAnalysis(duration: Duration(seconds: 30));

const String cMajorTempo = 'Tempo: 120.0 BPM, or 60.0 BPM (confidence 0.80)';
const String cMajorKey = 'Key: C major, or A minor (confidence 0.42)';

void main() {
  group('the figures in words', () {
    test('tempo and key with their candidates and confidences', () {
      expect(musicTempoText(cMajor.tempo), cMajorTempo);
      expect(musicKeyText(cMajor.key), cMajorKey);
      expect(
        musicKeyText(
          const MusicKeyEstimate(
            key: MusicKey(4, MusicMode.major),
            alternative: MusicKey(1, MusicMode.minor),
          ),
        ),
        'Key: E major, or C# minor (no confidence given)',
      );
    });

    test('none is said plainly', () {
      expect(musicTempoText(null), 'Tempo: none (no beat)');
      expect(musicKeyText(null), 'Key: none (no key)');
    });

    test('the report carries the figures', () {
      expect(musicFigures(cMajor), {
        'tempo': {'bpm': 120.0, 'alternative': 60.0, 'confidence': 0.8},
        'key': {'key': 'C major', 'alternative': 'A minor', 'confidence': 0.42},
      });
      expect(musicFigures(none), {'tempo': null, 'key': null});
    });
  });

  group('the check', () {
    test('either tempo candidate within 4 %, either key candidate', () {
      expect(musicMisses(cMajor, {'bpm': 120, 'key': 'C major'}), isEmpty);
      // The half, slightly off: the second candidate within 4 %.
      expect(musicMisses(cMajor, {'bpm': 62, 'key': 'A minor'}), isEmpty);
      expect(musicMisses(cMajor, {'bpm': 90, 'key': 'E major'}), [
        'tempo 120.0 or 60.0 BPM where 90 was made',
        'key C major or A minor where E major was made',
      ]);
      expect(musicMisses(none, {'bpm': 90, 'key': 'A minor'}), [
        'no tempo where 90 BPM was made',
        'no key where A minor was made',
      ]);
    });

    test('speech has no key', () {
      expect(musicMisses(none, const {}, expectNoKey: true), isEmpty);
      expect(musicMisses(cMajor, const {}, expectNoKey: true), [
        'a key (C major) in speech',
      ]);
    });
  });

  testWidgets('the whole chain shows tempo and key', (tester) async {
    Widget view(MusicAnalysis music) => MaterialApp(
      home: Scaffold(
        body: ChainAnalysisView(
          analysis: ChainAnalysis(
            signal: const AudioAnalysis(
              duration: Duration(seconds: 30),
              peakDbfs: -6,
              rmsDbfs: -20,
              loudness: Loudness(integrated: -23),
            ),
            speech: const [],
            turns: const [],
            events: const [],
            music: music,
          ),
        ),
      ),
    );
    await tester.pumpWidget(view(cMajor));
    expect(find.text(cMajorTempo), findsOneWidget);
    expect(find.text(cMajorKey), findsOneWidget);
    await tester.pumpWidget(view(none));
    expect(find.text('Tempo: none (no beat)'), findsOneWidget);
    expect(find.text('Key: none (no key)'), findsOneWidget);
  });

  for (final (String name, MusicAnalysis result, String tempo, String key) in [
    ('music', cMajor, cMajorTempo, cMajorKey),
    ('speech', none, 'Tempo: none (no beat)', 'Key: none (no key)'),
  ]) {
    testWidgets('the Analyse page shows tempo and key: $name', (tester) async {
      final List<FakeMusicAnalyzer> made = [];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AnalysisView(
              extractor: FakeMediaExtractor(),
              initialFixture: 'm120_c_major',
              openModels: ({bool transcriber = false}) async => AnalysisModels(
                speech: FakeSpeechDetector(),
                speakers: FakeSpeakerAnalyzer(),
                soundEvents: FakeSoundEventAnalyzer(),
              ),
              musicAnalyzer: () {
                final FakeMusicAnalyzer a = FakeMusicAnalyzer(result: result);
                made.add(a);
                return a;
              },
            ),
          ),
        ),
      );
      await tester.tap(find.text('Analyse'));
      for (int i = 0; i < 200 && find.text(key).evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      expect(find.text(tempo), findsOneWidget);
      expect(find.text(key), findsOneWidget);
      // One analyzer for the sound, fed all of it and disposed.
      expect(made, hasLength(1));
      expect(made.single.added, isNotEmpty);
      expect(made.single.finished, isTrue);
    });
  }
}
