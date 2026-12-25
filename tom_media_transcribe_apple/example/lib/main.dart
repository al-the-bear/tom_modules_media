/// Transcripts with Apple's Speech framework, on the device.
///
/// The screen transcribes a speech fixture with the recognizer of its
/// language and shows the transcript and its word error rate. With
/// `--dart-define=CHECK=true` it runs every fixture at start, holds each
/// word error rate to its bound, and writes the report to
/// `apple_check.json` in the application's support folder (an application
/// started from the Finder or `open` has no console), printing it as well.
///
/// macOS shows the Speech Recognition permission dialog only to an
/// application started as one: build it (`flutter build macos`) and start
/// it with `open`. Dictation must be on in System Settings.
///
/// The screen and the check are `tom_media_demo_kit`'s; this example gives
/// them Apple's recognizer ([apple]).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:tom_media_demo_kit/transcribe.dart';
import 'package:tom_media_transcribe_apple/tom_media_transcribe_apple.dart';
import 'package:tom_media_demo_kit/tom_media_demo_kit.dart'
    show demoCheckLines, DemoCheckValues;

const bool _check = bool.fromEnvironment('CHECK');

/// Apple's recognizer, made for the language of each fixture, held to the
/// word error rate measured on each plus three points, in percent.
final NamedTranscriber apple = NamedTranscriber(
  name: 'apple',
  opensPerLanguage: true,
  open: (TranscriberSetup setup) async =>
      AppleTranscriber(locale: setup.language ?? 'en-US'),
  werBounds: measuredWerBounds['apple']!,
);

/// How the check started with `CHECK=true` is going, shown above the
/// screen.
final ValueNotifier<String> _checkStatus = ValueNotifier('');

void main() {
  runApp(const AppleExampleApp());
  if (_check) unawaited(_runCheck());
}

Future<void> _runCheck() async {
  _checkStatus.value = 'checking';
  final TranscriptionCheckResult check = await runTranscriptionCheck(
    transcribers: [apple],
    log: (String line) => _checkStatus.value = 'checked $line',
  );
  final Map<String, Object?> report = {
    ...?check.figuresOf(apple.name),
    'failures': check.failures,
  };
  final String json = jsonEncode(report);
  demoCheckLines(
    'APPLE_CHECK',
    DemoCheckValues(report: report, failures: check.failures),
    failuresLine: false,
  ).forEach(debugPrint);
  final Directory support = await getApplicationSupportDirectory();
  await File('${support.path}/apple_check.json').writeAsString(json);
  _checkStatus.value = check.failures.isEmpty
      ? 'check passed'
      : '${check.failures}';
}

class AppleExampleApp extends StatelessWidget {
  const AppleExampleApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Apple transcript',
    theme: ThemeData(colorSchemeSeed: Colors.indigo),
    home: Scaffold(
      appBar: AppBar(title: const Text('Apple transcript')),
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
          Expanded(child: FixtureTranscriptionPanel(transcribers: [apple])),
        ],
      ),
    ),
  );
}
