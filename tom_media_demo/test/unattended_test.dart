import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_media_demo/checks/unattended.dart';
import 'package:tom_media_demo/services.dart';
import 'package:tom_media_demo/storage/storage_hub.dart';
import 'package:tom_media_demo_kit/tom_media_demo_kit.dart';
import 'package:tom_media_model/tom_media_model.dart';

/// Keeps what is saved, by name.
final class _Kept implements DemoStorage {
  final Map<String, String> saved = {};

  @override
  String get description => 'the server: ';

  @override
  Future<List<String>> listMedia() async => const [];

  @override
  Future<MediaSource> open(String path) => throw UnimplementedError();

  @override
  Future<String> save(String name, Uint8List bytes) async {
    saved[name] = utf8.decode(bytes);
    return '$description$name';
  }

  @override
  Future<String> saveSource(String name, MediaSource source) =>
      throw UnimplementedError();
}

void main() {
  test('a start without --run-checks is a normal start, whatever the system '
      'adds', () {
    expect(UnattendedRun.parse(const []), isNull);
    expect(
      UnattendedRun.parse(const ['-NSDocumentRevisionsDebugMode', 'YES']),
      isNull,
    );
    expect(UnattendedRun.parse(const ['--unknown']), isNull);
  });

  test('--run-checks alone runs every check with every model', () {
    final UnattendedRun run = UnattendedRun.parse(const ['--run-checks'])!;
    expect(run.checks, isNull);
    expect(run.models, isNull);
    expect(run.platformRecognizers, isTrue);
    expect(run.reportDir, isNull);
    expect(run.options.models, [
      'whisper-base',
      'whisper-small',
      'parakeet-v3',
    ]);
  });

  test('the checks, the models, the recognizers and the folder are chosen', () {
    final UnattendedRun run = UnattendedRun.parse(const [
      '--run-checks=extract,hour',
      '--models=whisper-base',
      '--no-platform-recognizers',
      r'--report-dir=C:\reports',
      '-psn_0_1234',
    ])!;
    expect(run.checks, ['extract', 'hour']);
    expect(run.options.models, ['whisper-base']);
    expect(run.options.platformRecognizers, isFalse);
    expect(run.reportDir, r'C:\reports');
  });

  test('an unknown check, model or switch is refused, naming it', () {
    expect(
      () => UnattendedRun.parse(const ['--run-checks=extract,nope']),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          'no check nope',
        ),
      ),
    );
    expect(
      () => UnattendedRun.parse(const ['--run-checks', '--models=tiny']),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          'no model tiny',
        ),
      ),
    );
    expect(
      () => UnattendedRun.parse(const ['--run-checks', '--fast']),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          'unknown switch --fast',
        ),
      ),
    );
  });

  test('--save-reports is chosen, also from a page address', () {
    expect(
      UnattendedRun.parse(const [
        '--run-checks',
        '--save-reports',
      ])!.saveReports,
      isTrue,
    );
    expect(UnattendedRun.parse(const ['--run-checks'])!.saveReports, isFalse);
  });

  group('a run with --save-reports', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('unattended'));
    tearDown(() => dir.deleteSync(recursive: true));

    // `apple` is not available under the test's platform, so no check runs
    // and the report is the device page alone.
    UnattendedRun run() => UnattendedRun.parse([
      '--run-checks=apple',
      '--save-reports',
      '--report-dir=${dir.path}',
    ])!;
    final DemoDevice device = DemoDevice.here(appName: 'test');

    test('saves the report to the storage and says where', () async {
      final _Kept kept = _Kept();
      final List<String> lines = [];
      final UnattendedOutcome outcome = await run().run(
        DemoServices(
          const DemoConfig(),
          storage: StorageHub(device: 'd', create: (_) => kept),
        ),
        device,
        out: lines.add,
      );
      expect(kept.saved.keys, ['report.md', 'report.json']);
      expect(kept.saved['report.md'], contains(device.toText()));
      expect(lines, contains('DEMO_SAVED the server: report.md'));
      expect(lines.last, 'DEMO_DONE passed');
      expect(outcome.exitCode, 0);
    });

    test('fails the run when there is no storage to save to', () async {
      final List<String> lines = [];
      final UnattendedOutcome outcome = await run().run(
        DemoServices(const DemoConfig(), storage: StorageHub(device: 'd')),
        device,
        out: lines.add,
      );
      expect(
        lines,
        contains('DEMO_SAVED none: this platform has no storage here'),
      );
      expect(lines.last, 'DEMO_DONE failed');
      expect(outcome.exitCode, 1);
    });
  });
}
