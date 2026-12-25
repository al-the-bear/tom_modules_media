/// Starts the demo on a real device and visits every entry: the
/// application builds, reads its device and shows each module's page.
///
/// `flutter test integration_test -d macos` (or `-d <device>`).
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tom_media_demo/device.dart';
import 'package:tom_media_demo/main.dart';
import 'package:tom_media_demo/services.dart';
import 'package:tom_media_demo/session.dart';
import 'package:tom_media_demo_kit/tom_media_demo_kit.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the demo starts and every entry opens', (tester) async {
    final DemoDevice device = await readDevice();
    // ignore: avoid_print
    print('DEMO_DEVICE ${device.toJson()}');
    expect(device.appName, 'Tom Media Demo');
    expect(device.memoryBytes, isNotNull);
    await tester.pumpWidget(
      TomMediaDemoApp(
        session: DemoSession(device),
        services: DemoServices(DemoConfig.fromEnvironment()),
      ),
    );
    await tester.pumpAndSettle();
    final Finder rail = find.byType(NavigationRail);
    expect(rail, findsOneWidget);
    for (final String entry in [
      'Device',
      'Record',
      'Camera',
      'Extract',
      'Transcribe',
      'Analyse',
      'Whole chain',
      'Storage',
      'Checks',
      'Guided runs',
      'Report',
    ]) {
      // A short window shows part of the rail; it scrolls.
      final Finder destination = find.descendant(
        of: rail,
        matching: find.text(entry),
      );
      await tester.ensureVisible(destination);
      await tester.pump();
      await tester.tap(destination);
      // A page may start a plugin (a camera, a recorder): give it a moment
      // rather than waiting for it to settle.
      await tester.pump(const Duration(milliseconds: 800));
      expect(
        find.descendant(of: find.byType(AppBar), matching: find.text(entry)),
        findsOneWidget,
        reason: entry,
      );
      expect(tester.takeException(), isNull, reason: entry);
    }
  });
}
