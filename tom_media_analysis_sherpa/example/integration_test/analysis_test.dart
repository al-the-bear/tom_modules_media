/// Every fixture through every kind of analysis, read by the platform's own
/// decoders, each result held to its bound.
///
/// `flutter test integration_test -d macos` (or `-d <device>`;
/// `--dart-define=MIRROR=<url>` for a mirror, `--dart-define=TRANSCRIPT=true`
/// to join a transcript with the speakers).
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tom_media_analysis_sherpa_example/check.dart';
import 'package:tom_media_analysis_sherpa_example/main.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('every fixture is analysed within its bounds', (tester) async {
    final AnalysisCheck check = await runAnalysisCheck(
      mirror: mirror,
      transcript: checkTranscript,
      threads: checkThreads,
      // ignore: avoid_print
      log: (String line) => print('ANALYSIS_LOG $line'),
    );
    for (final MapEntry<String, Object?> e in check.report.entries) {
      // ignore: avoid_print
      print('ANALYSIS_CHECK ${e.key} ${jsonEncode(e.value)}');
    }
    expect(check.failures, isEmpty);
  }, timeout: const Timeout(Duration(minutes: 120)));
}
