/// Records three seconds of video with the real camera plugins, the
/// preview on screen, and verifies what was recorded.
///
/// `flutter test integration_test -d macos` (or `-d <device>`).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tom_media_capture_camera_example/main.dart';
import 'package:tom_media_demo_kit/camera.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a moment of video records and reads back as recorded', (
    tester,
  ) async {
    await tester.pumpWidget(const CameraExampleApp(check: true));
    while (!cameraCheck.isCompleted) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    final CameraCheck check = await cameraCheck.future;
    final Map<String, Object?> report = check.report;
    // ignore: avoid_print
    print('CAMERA_CHECK $report');
    expect(report['failures'], isEmpty);
  }, timeout: const Timeout(Duration(minutes: 3)));
}
