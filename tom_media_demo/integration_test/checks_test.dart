/// Every automatic check of the demo, as *Run every automatic check* and
/// the release build's `--run-checks` run them, then the report written.
///
/// ```text
/// flutter test integration_test/checks_test.dart -d macos
/// flutter test integration_test/checks_test.dart -d <emulator> \
///   --dart-define=MODELS=whisper-base,parakeet-v3
/// ```
///
/// `CHECKS` (check ids) and `MODELS` (the transcript check's models) narrow
/// the run, as `--run-checks=` and `--models=` do. Under `flutter test` on
/// macOS the system recognizer asks the terminal for its permission and
/// macOS ends the application, so Apple's and Android's recognizers are
/// left out here (their lines say so); started from the app, they run.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tom_media_demo/checks/catalogue.dart';
import 'package:tom_media_demo/checks/unattended.dart';
import 'package:tom_media_demo/device.dart';
import 'package:tom_media_demo/services.dart';
import 'package:tom_media_demo_kit/tom_media_demo_kit.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('every automatic check runs and the report holds its lines', (
    tester,
  ) async {
    const String checks = String.fromEnvironment('CHECKS');
    const String models = String.fromEnvironment('MODELS');
    final UnattendedRun run = UnattendedRun.parse([
      checks.isEmpty ? '--run-checks' : '--run-checks=$checks',
      if (models.isNotEmpty) '--models=$models',
      '--no-platform-recognizers',
    ])!;
    final DemoServices services = DemoServices(DemoConfig.fromEnvironment());
    final UnattendedOutcome outcome = await run.run(
      services,
      await readDevice(),
      // ignore: avoid_print
      out: print,
    );
    final List<DemoCheck> expected = [
      for (final DemoCheck c in demoChecks)
        if (c.isAvailable(services) && (run.checks?.contains(c.id) ?? true)) c,
    ];
    expect(
      [for (final DemoReport r in outcome.reports) r.tag],
      [for (final DemoCheck c in expected) c.tag],
    );
    expect(outcome.markdownPath, isNotNull);
    final String text = outcome.report.toMarkdown();
    for (final DemoCheck c in expected) {
      expect(text, contains('${c.tag} '), reason: c.tag);
    }
    expect(
      {for (final DemoReport r in outcome.reports) r.tag: r.result.failures},
      {for (final DemoReport r in outcome.reports) r.tag: isEmpty},
    );
  }, timeout: const Timeout(Duration(minutes: 150)));
}
