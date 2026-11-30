/// Records every format the platform offers with the real `record` plugin
/// and verifies what was recorded.
///
/// `flutter test integration_test -d macos` (or `-d <device>`).
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tom_media_capture_record/tom_media_capture_record.dart';
import 'package:tom_media_capture_record_example/check.dart';
import 'package:tom_media_capture_record_example/host.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('every format offered records, and reads back as recorded', (
    tester,
  ) async {
    final RecordAudioRecorder recorder = RecordAudioRecorder(
      host: await createRecordHost(),
    );
    final RecordingCheck check = await runRecordingCheck(recorder);
    await recorder.dispose();
    // ignore: avoid_print
    print('RECORD_CHECK ${jsonEncode(check.report)}');
    expect(check.failures, isEmpty);
  }, timeout: const Timeout(Duration(minutes: 3)));
}
