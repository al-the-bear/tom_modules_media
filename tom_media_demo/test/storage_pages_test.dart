/// The pages that open and save through the storage: the Checks page's
/// *Save the reports* and the Storage page, over a storage that records.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_media_demo/checks/catalogue.dart';
import 'package:tom_media_demo/pages/checks_page.dart';
import 'package:tom_media_demo/pages/storage_page.dart';
import 'package:tom_media_demo/services.dart';
import 'package:tom_media_demo/session.dart';
import 'package:tom_media_demo/storage/storage_hub.dart';
import 'package:tom_media_demo/storage/storage_settings.dart';
import 'package:tom_media_demo_kit/tom_media_demo_kit.dart';
import 'package:tom_media_model/tom_media_model.dart' show MediaSource;

import 'shell_test.dart' show device, sampleReport;

/// A storage that keeps what is saved, by name.
final class _Recording implements DemoStorage {
  final Map<String, String> saved = {};
  List<String> media = const ['d/2026-12-09/101530_take.m4a'];

  @override
  String get description => 'GitHub owner/repo, tom_media_demo/';

  @override
  Future<List<String>> listMedia() async => media;

  @override
  Future<MediaSource> open(String path) async => MediaSource.file(path);

  @override
  Future<String> save(String name, Uint8List bytes) async {
    saved[name] = utf8.decode(bytes);
    return '$description$name';
  }

  @override
  Future<String> saveSource(String name, MediaSource source) async =>
      save(name, Uint8List(0));
}

Widget host(Widget body) => MaterialApp(home: Scaffold(body: body));

void main() {
  testWidgets('Save the reports writes the run report and every check, '
      'the device page at the top', (WidgetTester tester) async {
    final _Recording storage = _Recording();
    final DemoServices services = DemoServices(
      const DemoConfig(),
      storage: StorageHub(device: 'Test_Bench', create: (_) => storage),
    );
    final DemoSession session = DemoSession(device)..addReport(sampleReport());
    await tester.pumpWidget(
      host(
        ChecksPage(
          session: session,
          services: services,
          options: CheckOptions(),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('save-reports')));
    await tester.pumpAndSettle();
    expect(storage.saved.keys, [
      'report.md',
      'report.json',
      'check_EXTRACT_CHECK.txt',
    ]);
    expect(storage.saved['report.md'], startsWith('# Tom Media Demo report'));
    expect(
      storage.saved['report.md'],
      contains('Platform: Test\nOS: Test OS 1\nModel: Bench'),
    );
    final String check = storage.saved['check_EXTRACT_CHECK.txt']!;
    expect(check, contains('Platform: Test'));
    expect(check, contains('EXTRACT_CHECK_FAILURES []'));
    expect(find.textContaining('Saved 3 files'), findsOneWidget);
  });

  testWidgets('without a storage, or before any check ran, nothing is '
      'offered to save', (WidgetTester tester) async {
    final DemoServices none = DemoServices(const DemoConfig());
    await tester.pumpWidget(
      host(
        ChecksPage(
          session: DemoSession(device)..addReport(sampleReport()),
          services: none,
          options: CheckOptions(),
        ),
      ),
    );
    final Finder button = find.byKey(const Key('save-reports'));
    expect(tester.widget<ButtonStyleButton>(button).onPressed, isNull);

    final DemoServices some = DemoServices(
      const DemoConfig(),
      storage: StorageHub(device: 'd', create: (_) => _Recording()),
    );
    await tester.pumpWidget(
      host(
        ChecksPage(
          session: DemoSession(device),
          services: some,
          options: CheckOptions(),
        ),
      ),
    );
    expect(tester.widget<ButtonStyleButton>(button).onPressed, isNull);
  });

  testWidgets('the Storage page says where saves go and lists the media '
      'there', (WidgetTester tester) async {
    final _Recording storage = _Recording()
      ..media = const ['a/2026-12-09/1_x.m4a', 'a/2026-12-09/2_y.mp4'];
    await tester.pumpWidget(
      host(
        StoragePage(
          hub: StorageHub(device: 'Test_Bench', create: (_) => storage),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining(
        'Saves go to GitHub owner/repo, tom_media_demo/Test_Bench/<date>/',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('is public'), findsOneWidget);
    await tester.tap(find.byKey(const Key('storage-list')));
    await tester.pumpAndSettle();
    expect(
      find.text('2 media files: a/2026-12-09/1_x.m4a, a/2026-12-09/2_y.mp4'),
      findsOneWidget,
    );
  });

  testWidgets('an empty list says what is listed and which folder to pick', (
    WidgetTester tester,
  ) async {
    final _Recording storage = _Recording()..media = const [];
    final StorageHub hub = StorageHub(
      device: 'd',
      settings: const StorageSettings(
        kind: StorageKind.folder,
        folder: '/Users/me/Media',
      ),
      create: (_) => storage,
    );
    await tester.pumpWidget(host(StoragePage(hub: hub)));
    await tester.tap(find.byKey(const Key('storage-list')));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('reports and transcripts saved there are not listed'),
      findsOneWidget,
    );
    expect(
      find.textContaining(
        'Pick the folder that holds tom_media_demo, not a folder inside it.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('a platform without storage says so', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(host(StoragePage(hub: StorageHub(device: 'd'))));
    await tester.pumpAndSettle();
    expect(find.textContaining('This page has no storage'), findsOneWidget);
  });

  testWidgets('a page served by the demo server saves through it', (
    WidgetTester tester,
  ) async {
    final StorageHub hub = StorageHub(
      device: 'Web_Chrome',
      create: (_) => _Recording(),
      throughServer: true,
    );
    await tester.pumpWidget(host(StoragePage(hub: hub)));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('storage-through-server')), findsOneWidget);
    expect(find.byKey(const Key('storage-set-token')), findsNothing);
    expect(find.byKey(const Key('storage-repository')), findsNothing);
    expect(
      find.textContaining('GitHub owner/repo, tom_media_demo/Web_Chrome/'),
      findsOneWidget,
    );
  });
}
