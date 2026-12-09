import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_media_demo/main.dart';
import 'package:tom_media_demo/services.dart';
import 'package:tom_media_demo/shell.dart';
import 'package:tom_media_demo_kit/tom_media_demo_kit.dart';

const List<String> entries = [
  'Device',
  'Record',
  'Camera',
  'Extract',
  'Transcribe',
  'Analyse',
  'Whole chain',
  'Checks',
];

const DemoDevice device = DemoDevice(
  platform: 'Test',
  osVersion: 'Test OS 1',
  model: 'Bench',
  processors: 8,
  memoryBytes: 16 << 30,
  appName: 'Tom Media Demo',
  appVersion: '0.1.0+1',
);

Widget app() => TomMediaDemoApp(
  session: DemoSession(device),
  services: DemoServices(const DemoConfig()),
);

void main() {
  testWidgets('a wide window shows every entry in the rail, the device '
      'page first', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    for (final String entry in entries) {
      expect(
        find.descendant(
          of: find.byType(NavigationRail),
          matching: find.text(entry),
        ),
        findsOneWidget,
        reason: entry,
      );
    }
    // The device page is the first, with the text every report starts with.
    expect(find.textContaining('Platform: Test'), findsOneWidget);
    expect(find.textContaining('Memory: 16.0 GB'), findsOneWidget);
    expect(find.textContaining('App: Tom Media Demo 0.1.0+1'), findsOneWidget);
  });

  testWidgets('a phone lists every entry in the drawer', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.byType(NavigationRail), findsNothing);
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    for (final String entry in entries) {
      expect(
        find.descendant(
          of: find.byType(NavigationDrawer),
          matching: find.text(entry),
        ),
        findsOneWidget,
        reason: entry,
      );
    }
  });

  testWidgets('the Checks page lists every check, and a report once made', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final DemoSession session = DemoSession(device);
    await tester.pumpWidget(
      TomMediaDemoApp(
        session: session,
        services: DemoServices(const DemoConfig()),
      ),
    );
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationRail),
        matching: find.text('Checks'),
      ),
    );
    await tester.pumpAndSettle();
    for (final String check in [
      'Recording',
      'Extraction',
      'Transcription (sherpa-onnx)',
      'Analysis',
      'Whole chain',
    ]) {
      expect(
        find.descendant(of: find.byType(ListTile), matching: find.text(check)),
        findsOneWidget,
        reason: check,
      );
    }
    expect(find.textContaining('None yet'), findsOneWidget);
    session.addReport(
      DemoReport(
        title: 'Extraction',
        result: DemoCheckValues(failures: ['one bound missed']),
        device: device,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('1 failed'), findsOneWidget);
    expect(find.textContaining('None yet'), findsNothing);
  });

  test('a report starts with the device and ends with the figures', () {
    final String text = DemoReport(
      title: 'Extraction',
      result: DemoCheckValues(report: {'files': 6}),
      device: device,
    ).toText();
    expect(text.split('\n').first, '# Extraction');
    expect(text, contains('Platform: Test\nOS: Test OS 1\nModel: Bench'));
    expect(text, contains('Result: passed'));
    expect(text, contains('"files": 6'));
  });
}
