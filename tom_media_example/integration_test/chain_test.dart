/// The whole chain on the platform it runs on: the sample video extracted,
/// transcribed by every engine the platform has, analysed, joined and
/// exported, each result held to its bound (`lib/check.dart`).
///
/// `flutter test integration_test -d macos` (or `-d <device>`); the same
/// `--dart-define`s as the app's check: `MODELS`, `MIRROR`, `THREADS`,
/// `RECORD`.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tom_media_example/check.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the chain runs within its bounds', (tester) async {
    final List<String> failures = await runChainCheck(
      CheckSettings.fromEnvironment(),
    );
    expect(failures, isEmpty);
  }, timeout: const Timeout(Duration(minutes: 120)));
}
