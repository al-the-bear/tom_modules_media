/// Transcripts with `tom_media_transcribe_sherpa`.
///
/// `flutter run` shows a screen: choose a model and a speech fixture, fetch
/// the model (once; it stays in the store), and see the transcript. With
/// `--dart-define=CHECK=true` it runs the check instead: every fixture
/// through every model of `--dart-define=MODELS=whisper-base,parakeet-v3`
/// (the default), each word error rate held to its bound, printing
/// `TRANSCRIPT_CHECK <model> {json}` per model and
/// `TRANSCRIPT_CHECK_FAILURES [...]`. `--dart-define=MIRROR=<url>` fetches
/// the models from a mirror instead of sherpa-onnx's release (a browser
/// needs one that sends CORS headers). `--dart-define=SPEAKERS=true` also
/// separates the speakers of `en_two`.
///
/// The screen and the check are `tom_media_demo_kit`'s; this example makes
/// the sherpa transcribers they run (`sherpa_transcribers.dart`).
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:tom_media_demo_kit/transcribe.dart';
import 'package:tom_media_transcribe_sherpa/tom_media_transcribe_sherpa.dart';

import 'sherpa_transcribers.dart';
import 'store.dart';

const bool _check = bool.fromEnvironment('CHECK');
const String _models = String.fromEnvironment(
  'MODELS',
  defaultValue: 'whisper-base,parakeet-v3',
);
const String _mirror = String.fromEnvironment('MIRROR');

/// The threads a model computes with (`THREADS`, default 4; one is the
/// better choice on a machine busy with other work).
const int checkThreads = int.fromEnvironment('THREADS', defaultValue: 4);

/// Whether the check also separates the speakers of `en_two`.
const bool checkSpeakers = bool.fromEnvironment('SPEAKERS');

/// The models the check runs.
List<String> get checkModels =>
    _models.split(',').map((String m) => m.trim()).toList();

/// The mirror the models come from; null: sherpa-onnx's release.
Uri? get mirror => _mirror.isEmpty ? null : Uri.parse(_mirror);

/// How the check started with `CHECK=true` is going, shown above the
/// screen.
final ValueNotifier<String> _checkStatus = ValueNotifier('');

void main() {
  runApp(const TranscriptExampleApp());
  if (_check) unawaited(_runCheck());
}

Future<void> _runCheck() async {
  _checkStatus.value = 'checking ${checkModels.join(', ')}';
  final TranscriptionCheckResult check = await runSherpaTranscriptCheck(
    models: checkModels,
    mirror: mirror,
    speakers: checkSpeakers,
    threads: checkThreads,
    log: (String line) => debugPrint('TRANSCRIPT_LOG $line'),
  );
  // One line per model: the iOS and Android logs cut long lines.
  for (final MapEntry<String, Object?> e in check.report.entries) {
    debugPrint('TRANSCRIPT_CHECK ${e.key} ${jsonEncode(e.value)}');
  }
  debugPrint('TRANSCRIPT_CHECK_FAILURES ${jsonEncode(check.failures)}');
  _checkStatus.value = check.failures.isEmpty
      ? 'check passed'
      : check.failures.join('\n');
}

class TranscriptExampleApp extends StatelessWidget {
  const TranscriptExampleApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Transcript',
    theme: ThemeData(colorSchemeSeed: Colors.teal),
    home: const TranscriptScreen(),
  );
}

class TranscriptScreen extends StatelessWidget {
  const TranscriptScreen({super.key});

  Future<void> _showLicences(BuildContext context) async {
    final MediaModelStore store = await exampleModelStore(mirror: mirror);
    final List<ModelLicence> licences = await store.licences();
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Models'),
        content: SingleChildScrollView(
          child: Text(licences.map((l) => l.toText()).join('\n\n')),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Transcript'),
      actions: [
        IconButton(
          tooltip: 'Model licences',
          icon: const Icon(Icons.info_outline),
          onPressed: () => _showLicences(context),
        ),
      ],
    ),
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_check)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: ValueListenableBuilder<String>(
              valueListenable: _checkStatus,
              builder: (_, String status, _) => Text(status),
            ),
          ),
        Expanded(
          child: FixtureTranscriptionPanel(
            transcribers: [
              for (final String name in modelsByName.keys)
                sherpaTranscriber(name, mirror: mirror),
            ],
          ),
        ),
      ],
    ),
  );
}
