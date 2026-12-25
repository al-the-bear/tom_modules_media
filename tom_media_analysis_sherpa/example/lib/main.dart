/// Audio analysis with `tom_media_analysis_dart` and
/// `tom_media_analysis_sherpa`.
///
/// `flutter run` shows a screen: choose a fixture and analyse it — the
/// loudness, the waveform with the speech stretches and the speakers
/// marked under it, the spectrogram, and the sound events (the models are
/// fetched once and stay in the store). With `--dart-define=CHECK=true` it
/// runs the check instead, printing `ANALYSIS_LOG` per fixture,
/// `ANALYSIS_CHECK <key> {json}` and `ANALYSIS_CHECK_FAILURES [...]`.
/// `--dart-define=MIRROR=<url>` fetches the models from a mirror instead of
/// sherpa-onnx's release (a browser needs one that sends CORS headers);
/// `--dart-define=TRANSCRIPT=true` also joins a transcript (Whisper base)
/// with the speakers; `--dart-define=THREADS=<n>` (default 2) sets the
/// threads the models compute with.
///
/// The screen and the check are `tom_media_demo_kit`'s; this example opens
/// sherpa-onnx's analyzers (`models.dart`) and the platform's decoders for
/// them.
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:tom_media_analysis_dart/tom_media_analysis_dart.dart'
    show DartMusicAnalyzer;
import 'package:tom_media_demo_kit/analysis.dart';
import 'package:tom_media_extract_platform/tom_media_extract_platform.dart'
    show PlatformMediaExtractor;

import 'models.dart';
import 'package:tom_media_demo_kit/tom_media_demo_kit.dart'
    show demoCheckLines, DemoCheckLineStyle;

const bool _check = bool.fromEnvironment('CHECK');
const String _mirror = String.fromEnvironment('MIRROR');

/// Whether the check also joins a transcript with the speakers.
const bool checkTranscript = bool.fromEnvironment('TRANSCRIPT');

/// The threads the models compute with.
const int checkThreads = int.fromEnvironment('THREADS', defaultValue: 2);

/// The mirror the models come from; null: sherpa-onnx's release.
Uri? get mirror => _mirror.isEmpty ? null : Uri.parse(_mirror);

/// sherpa-onnx's analyzers, as the defines set them.
AnalysisModelsOpener get exampleModels =>
    sherpaAnalysisModels(mirror: mirror, threads: checkThreads);

/// What the check's sound-event reason must contain: sherpa-onnx's
/// WebAssembly build has no audio tagging, so the browser has none.
String? get soundEventsUnavailableBecause => kIsWeb ? 'WebAssembly' : null;

/// Runs the check with the platform's decoders and sherpa-onnx's models.
Future<AnalysisCheck> runExampleCheck({void Function(String line)? log}) =>
    runAnalysisCheck(
      PlatformMediaExtractor(),
      openModels: exampleModels,
      musicAnalyzer: DartMusicAnalyzer.new,
      transcript: checkTranscript,
      soundEventsUnavailableBecause: soundEventsUnavailableBecause,
      log: log,
    );

void main() => runApp(const AnalysisExampleApp());

class AnalysisExampleApp extends StatelessWidget {
  const AnalysisExampleApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Analysis',
    theme: ThemeData(colorSchemeSeed: Colors.indigo),
    home: Scaffold(
      appBar: AppBar(title: const Text('Analysis')),
      body: _check
          ? const _CheckRun()
          : AnalysisView(
              extractor: PlatformMediaExtractor(),
              openModels: exampleModels,
              musicAnalyzer: DartMusicAnalyzer.new,
            ),
    ),
  );
}

/// Runs the check at once and prints it, line by line: the iOS and
/// Android logs cut long lines.
class _CheckRun extends StatefulWidget {
  const _CheckRun();

  @override
  State<_CheckRun> createState() => _CheckRunState();
}

class _CheckRunState extends State<_CheckRun> {
  String _status = 'checking';

  @override
  void initState() {
    super.initState();
    unawaited(_run());
  }

  Future<void> _run() async {
    final AnalysisCheck check = await runExampleCheck(
      log: (String line) => debugPrint('ANALYSIS_LOG $line'),
    );
    demoCheckLines(
      'ANALYSIS_CHECK',
      check,
      style: DemoCheckLineStyle.keyedEntries,
    ).forEach(debugPrint);
    if (mounted) {
      setState(
        () => _status = check.failures.isEmpty
            ? 'check passed'
            : check.failures.join('\n'),
      );
    }
  }

  @override
  Widget build(BuildContext context) =>
      ListView(padding: const EdgeInsets.all(16), children: [Text(_status)]);
}
