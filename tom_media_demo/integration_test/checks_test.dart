/// Every automatic check of the demo, as *Run every automatic check* runs
/// them, then the report written as the Report page writes it.
///
/// `flutter test integration_test/checks_test.dart -d macos`. Under
/// `flutter test` on macOS the system recognizer asks the terminal for its
/// permission and macOS ends the application, so Apple's check is left out
/// here (its line says so); started from the app, it runs.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tom_media_demo/checks/catalogue.dart';
import 'package:tom_media_demo/device.dart';
import 'package:tom_media_demo/report/run_report.dart';
import 'package:tom_media_demo/services.dart';
import 'package:tom_media_demo/session.dart';
import 'package:tom_media_demo/session_store.dart';
import 'package:tom_media_demo_kit/tom_media_demo_kit.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('every automatic check runs and the report holds its lines', (
    tester,
  ) async {
    final DemoServices services = DemoServices(DemoConfig.fromEnvironment());
    final DemoSession session = DemoSession(await readDevice());
    final List<DemoReport> reports = await runAllChecks(
      services,
      session,
      CheckOptions(platformRecognizers: false),
      // ignore: avoid_print
      onCheck: (DemoCheck c) => print('DEMO_CHECK_START ${c.id}'),
    );
    final RunReport report = RunReport(session);
    final String folder = (await reportFolder())!;
    final String md = await writeReportFile(
      folder,
      '${report.fileStem}.md',
      report.toMarkdown(),
    );
    final String json = await writeReportFile(
      folder,
      '${report.fileStem}.json',
      report.toJsonText(),
    );
    // ignore: avoid_print
    print('DEMO_REPORT $md\nDEMO_REPORT $json');
    for (final DemoReport r in reports) {
      // ignore: avoid_print
      print('DEMO_RESULT ${r.tag} ${r.passed ? 'passed' : r.result.failures}');
    }
    final List<DemoCheck> expected = [
      for (final DemoCheck c in demoChecks)
        if (c.isAvailable(services)) c,
    ];
    expect(
      [for (final DemoReport r in reports) r.tag],
      [for (final DemoCheck c in expected) c.tag],
    );
    final String text = report.toMarkdown();
    for (final DemoCheck c in expected) {
      expect(text, contains('${c.tag} '), reason: c.tag);
    }
    expect(
      {for (final DemoReport r in reports) r.tag: r.result.failures},
      {for (final DemoReport r in reports) r.tag: isEmpty},
    );
  }, timeout: const Timeout(Duration(minutes: 150)));
}
