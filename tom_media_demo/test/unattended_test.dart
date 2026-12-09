import 'package:flutter_test/flutter_test.dart';
import 'package:tom_media_demo/checks/unattended.dart';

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
}
