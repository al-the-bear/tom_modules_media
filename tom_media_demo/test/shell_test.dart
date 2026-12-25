import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_media_demo/checks/catalogue.dart';
import 'package:tom_media_demo/guided/guided_pages.dart';
import 'package:tom_media_demo/guided/runs.dart';
import 'package:tom_media_demo/main.dart';
import 'package:tom_media_demo/report/run_report.dart';
import 'package:tom_media_demo/sections.dart';
import 'package:tom_media_demo/services.dart';
import 'package:tom_media_demo/session.dart';
import 'package:tom_media_demo/session_store.dart';
import 'package:tom_media_demo_kit/tom_media_demo_kit.dart';

const List<String> entries = [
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

Widget app([DemoSession? session]) => TomMediaDemoApp(
  session: session ?? DemoSession(device),
  services: DemoServices(const DemoConfig()),
);

void wide(WidgetTester tester) {
  tester.view.physicalSize = const Size(1400, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> openEntry(WidgetTester tester, String entry) async {
  await tester.tap(
    find.descendant(
      of: find.byType(NavigationRail),
      matching: find.text(entry),
    ),
  );
  await tester.pumpAndSettle();
}

DemoReport sampleReport({List<String> failures = const []}) => DemoReport(
  title: 'Extraction',
  result: DemoCheckValues(report: {'h264_aac.mp4': 'ok'}, failures: failures),
  device: device,
  tag: 'EXTRACT_CHECK',
  lines: const [
    'EXTRACT_CHECK {"h264_aac.mp4":"ok"}',
    'EXTRACT_CHECK_FAILURES []',
  ],
  elapsed: const Duration(milliseconds: 2500),
);

void main() {
  testWidgets('a wide window shows every entry in the rail, the device '
      'page first', (WidgetTester tester) async {
    wide(tester);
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
    expect(find.textContaining('Platform: Test'), findsOneWidget);
    expect(find.textContaining('Memory: 16.0 GB'), findsOneWidget);
    expect(find.textContaining('App: Tom Media Demo 0.1.0+1'), findsOneWidget);
  });

  testWidgets('on a short wide window the rail scrolls to its last entry', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final Finder last = find.descendant(
      of: find.byType(NavigationRail),
      matching: find.text('Report'),
    );
    await tester.scrollUntilVisible(
      last,
      100,
      scrollable: find
          .ancestor(
            of: find.byType(NavigationRail),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(last);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: find.byType(AppBar), matching: find.text('Report')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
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

  testWidgets('the Checks page has a button per check with its tag, the '
      'run-all button and the results', (WidgetTester tester) async {
    wide(tester);
    final DemoSession session = DemoSession(device);
    await tester.pumpWidget(app(session));
    await openEntry(tester, 'Checks');
    expect(find.text('Run every automatic check'), findsOneWidget);
    final DemoServices services = DemoServices(const DemoConfig());
    for (final DemoCheck c in demoChecks) {
      expect(
        find.byKey(ValueKey<String>('check-${c.id}')),
        c.isAvailable(services) ? findsOneWidget : findsNothing,
        reason: c.id,
      );
    }
    // flutter test runs as Android: its recognizer's check, not Apple's.
    expect(find.text('ANDROID_CHECK'), findsOneWidget);
    expect(find.text('APPLE_CHECK'), findsNothing);
    expect(find.textContaining('None yet'), findsOneWidget);
    session.addReport(sampleReport(failures: ['one bound missed']));
    await tester.pumpAndSettle();
    expect(find.textContaining('1 failed'), findsOneWidget);
  });

  testWidgets('the transcript check offers each model with size and licence', (
    WidgetTester tester,
  ) async {
    wide(tester);
    await tester.pumpWidget(app());
    await openEntry(tester, 'Checks');
    await tester.tap(find.byKey(const ValueKey<String>('check-transcript')));
    await tester.pumpAndSettle();
    for (final String m in ['whisper-base', 'whisper-small', 'parakeet-v3']) {
      final Finder chip = find.byKey(ValueKey<String>('model-$m'));
      expect(chip, findsOneWidget);
      expect(
        find.descendant(of: chip, matching: find.textContaining(' MB, ')),
        findsOneWidget,
      );
    }
    await tester.tap(find.byKey(const ValueKey<String>('model-whisper-small')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FilterChip>(
            find.byKey(const ValueKey<String>('model-whisper-small')),
          )
          .selected,
      isFalse,
    );
  });

  testWidgets('a guided run: an observed step keeps its outcome and note, '
      'and the report says them', (WidgetTester tester) async {
    wide(tester);
    final DemoSession session = DemoSession(device);
    await tester.pumpWidget(app(session));
    await openEntry(tester, 'Guided runs');
    for (final GuidedRun run in guidedRuns) {
      expect(find.byKey(ValueKey<String>('run-${run.id}')), findsOneWidget);
    }
    await tester.tap(find.byKey(const ValueKey<String>('run-audiovideohand1')));
    await tester.pumpAndSettle();
    final GuidedRun run = guidedRuns.first;
    final GuidedStep lock = run.steps.firstWhere(
      (GuidedStep s) => s.id == 'lock-audio',
    );
    final Finder card = find.byKey(ValueKey<String>(run.keyOf(lock)));
    await tester.scrollUntilVisible(
      card,
      300,
      scrollable: find
          .descendant(
            of: find.byType(GuidedRunPage),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: card, matching: find.text('paused')));
    await tester.tap(
      find.descendant(of: card, matching: find.text('file plays to its end')),
    );
    await tester.enterText(
      find.descendant(of: card, matching: find.byType(TextField)),
      'resumed after unlock',
    );
    await tester.tap(
      find.descendant(of: card, matching: find.byType(Checkbox)),
    );
    await tester.pumpAndSettle();
    final GuidedStepState state = session.step(run.keyOf(lock));
    expect(state.done, isTrue);
    expect(state.outcome, StepOutcome.paused);
    expect(state.filePlays, isTrue);
    expect(state.note, 'resumed after unlock');
    final String md = RunReport(session).toMarkdown();
    expect(md, contains('### Recording on a real iPhone or iPad'));
    expect(
      md,
      contains('- [x] Lock the screen for 20 s while recording audio'),
    );
    expect(md, contains('paused, the file plays'));
    expect(md, contains('  > resumed after unlock'));
  });

  testWidgets('the report page shows the report with every check line', (
    WidgetTester tester,
  ) async {
    wide(tester);
    final DemoSession session = DemoSession(device)..addReport(sampleReport());
    await tester.pumpWidget(app(session));
    await openEntry(tester, 'Report');
    expect(find.text('Save'), findsOneWidget);
    expect(find.text('Share'), findsOneWidget);
    expect(find.text('Copy'), findsOneWidget);
    expect(find.textContaining('EXTRACT_CHECK_FAILURES []'), findsOneWidget);
  });

  group('the report', () {
    test('Markdown: the device, each check with its lines and time, and '
        'every line at the end', () {
      final DemoSession session = DemoSession(device)
        ..addReport(sampleReport());
      final RunReport report = RunReport(
        session,
        at: DateTime.utc(2026, 12, 9, 14, 5),
      );
      final String md = report.toMarkdown();
      expect(md, startsWith('# Tom Media Demo report'));
      expect(md, contains('Platform: Test\nOS: Test OS 1\nModel: Bench'));
      expect(md, contains('### Extraction\n\nPassed, '));
      expect(md, contains('took 2.5 s'));
      expect(
        md.split('## Every check line').last,
        contains(
          'EXTRACT_CHECK {"h264_aac.mp4":"ok"}\nEXTRACT_CHECK_FAILURES []',
        ),
      );
      expect(md, contains('No guided step was noted.'));
      expect(report.fileStem, 'tom_media_report_Test_Bench_20261209T1405Z');
      const DemoDevice mac = DemoDevice(
        platform: 'macOS',
        osVersion: '15.6',
        model: 'MacBook Pro (16-inch, 2021)',
        processors: 10,
        memoryBytes: 32 << 30,
        appName: 'Tom Media Demo',
        appVersion: '0.1.0+1',
      );
      expect(
        RunReport(
          DemoSession(mac),
          at: DateTime.utc(2026, 12, 9, 14, 5),
        ).fileStem,
        'tom_media_report_macOS_MacBook_Pro_16_inch_2021_20261209T1405Z',
      );
    });

    test('JSON: the device, the checks with their lines, the guided notes', () {
      final DemoSession session = DemoSession(device)
        ..addReport(sampleReport())
        ..updateStep(
          'audiovideohand2/formats',
          GuidedStepState(note: 'AMR 0.1 MB', done: true),
        );
      final Map<String, Object?> json =
          jsonDecode(RunReport(session).toJsonText()) as Map<String, Object?>;
      expect((json['device']! as Map<String, Object?>)['model'], 'Bench');
      final Map<String, Object?> check =
          (json['checks']! as List<Object?>).single! as Map<String, Object?>;
      expect(check['tag'], 'EXTRACT_CHECK');
      expect(check['lines'], hasLength(2));
      expect(check.containsKey('text'), isFalse);
      final Map<String, Object?> guided =
          (json['guided']! as List<Object?>).single! as Map<String, Object?>;
      expect(guided['run'], 'audiovideohand2');
      expect(
        (guided['steps']! as List<Object?>).cast<Map<String, Object?>>().where(
          (Map<String, Object?> s) => s['note'] == 'AMR 0.1 MB',
        ),
        hasLength(1),
      );
    });
  });

  test('a session is kept between starts', () async {
    final Directory dir = await Directory.systemTemp.createTemp('demo_session');
    addTearDown(() => dir.delete(recursive: true));
    final SessionStore store = SessionStore(File('${dir.path}/s.json'));
    final DemoSession first = DemoSession(device, store: store)
      ..addReport(sampleReport())
      ..updateStep(
        'audiovideohand1/call-video',
        GuidedStepState(outcome: StepOutcome.ended, filePlays: false),
      );
    await first.saved;
    final DemoSession again = await DemoSession.open(device, store: store);
    expect(again.checks.single['tag'], 'EXTRACT_CHECK');
    expect(again.step('audiovideohand1/call-video').outcome, StepOutcome.ended);
    expect(again.step('audiovideohand1/call-video').filePlays, isFalse);
    expect(again.started.isAtSameMomentAs(first.started), isTrue);
  });

  test('every guided step points at a check or an entry the demo has, and '
      'every by-hand todo is a run', () {
    final List<String> titles = [
      for (final s in demoSections(
        DemoServices(const DemoConfig()),
        CheckOptions(),
      ))
        s.title,
    ];
    final Set<String> checkIds = {for (final DemoCheck c in demoChecks) c.id};
    expect(
      [for (final GuidedRun r in guidedRuns) r.id],
      [for (int i = 1; i <= 7; i++) 'audiovideohand$i'],
    );
    for (final GuidedRun run in guidedRuns) {
      final Set<String> ids = {};
      for (final GuidedStep s in run.steps) {
        expect(ids.add(s.id), isTrue, reason: '${run.id}/${s.id} twice');
        switch (s.kind) {
          case StepKind.check:
            expect(checkIds, contains(s.target), reason: run.keyOf(s));
          case StepKind.open:
            expect(titles, contains(s.target), reason: run.keyOf(s));
          case StepKind.observe || StepKind.instruct:
            if (s.target != null) {
              expect(titles, contains(s.target), reason: run.keyOf(s));
            }
        }
      }
    }
  });

  test('every check has its tag and writes the lines its terminal run '
      'prints', () {
    final Map<String, String> tags = {
      for (final DemoCheck c in demoChecks) c.id: c.tag,
    };
    expect(tags, {
      'record': 'RECORD_CHECK',
      'camera': 'CAMERA_CHECK',
      'extract': 'EXTRACT_CHECK',
      'hour': 'EXTRACT_HOUR',
      'transcript': 'TRANSCRIPT_CHECK',
      'apple': 'APPLE_CHECK',
      'android': 'ANDROID_CHECK',
      'analysis': 'ANALYSIS_CHECK',
      'chain': 'EXAMPLE_CHECK',
    });
    expect(
      checkNamed('transcript').linesOf(
        DemoCheckValues(
          report: {
            'whisper-base': {'en_clean': 6},
          },
        ),
      ),
      [
        'TRANSCRIPT_CHECK whisper-base {"en_clean":6}',
        'TRANSCRIPT_CHECK_FAILURES []',
      ],
    );
  });
}
