/// The demo's Analysis check, as its Checks page runs it: every analysis
/// fixture through the demo's own extractor and sherpa-onnx's analyzers,
/// each result held to its bound.
///
/// `flutter test integration_test/analysis_check_test.dart -d macos`.
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tom_media_demo/services.dart';
import 'package:tom_media_demo_kit/analysis.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the Analysis check passes', (tester) async {
    final DemoServices services = DemoServices(DemoConfig.fromEnvironment());
    final AnalysisCheck check = await runAnalysisCheck(
      services.extractor,
      openModels: services.analysisModels,
      musicAnalyzer: services.musicAnalyzer,
      // ignore: avoid_print
      log: (String line) => print('DEMO_ANALYSIS $line'),
    );
    // ignore: avoid_print
    print('DEMO_ANALYSIS_FAILURES ${jsonEncode(check.failures)}');
    expect(check.failures, isEmpty);
  }, timeout: const Timeout(Duration(minutes: 60)));
}
