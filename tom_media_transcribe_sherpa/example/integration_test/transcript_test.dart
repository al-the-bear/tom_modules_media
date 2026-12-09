/// Every speech fixture through the real engine and models, each word error
/// rate held to its bound.
///
/// `flutter test integration_test -d macos --dart-define=MODELS=whisper-base,whisper-small,parakeet-v3`
/// (or `-d <device>`; `--dart-define=MIRROR=<url>` for a mirror).
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tom_media_demo_kit/transcribe.dart';
import 'package:tom_media_transcribe_sherpa_example/main.dart';
import 'package:tom_media_transcribe_sherpa_example/sherpa_transcribers.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('every fixture is transcribed within its bound', (tester) async {
    final TranscriptionCheckResult check = await runSherpaTranscriptCheck(
      models: checkModels,
      mirror: mirror,
      speakers: checkSpeakers,
      threads: checkThreads,
      // ignore: avoid_print
      log: (String line) => print('TRANSCRIPT_LOG $line'),
    );
    for (final MapEntry<String, Object?> e in check.report.entries) {
      // ignore: avoid_print
      print('TRANSCRIPT_CHECK ${e.key} ${jsonEncode(e.value)}');
    }
    expect(check.failures, isEmpty);
  }, timeout: const Timeout(Duration(minutes: 180)));
}
