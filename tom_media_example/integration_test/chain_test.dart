/// The whole chain on the platform it runs on: the sample video extracted,
/// transcribed by every engine the platform has, analysed, joined and
/// exported, each result held to its bound (`tom_media_demo_kit`'s
/// `runChainCheck`, over the example's implementations).
///
/// `flutter test integration_test -d macos` (or `-d <device>`); the same
/// `--dart-define`s as the app's check: `MODELS`, `MIRROR`, `THREADS`,
/// `RECORD`.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tom_media_demo_kit/chain.dart';
import 'package:tom_media_example/chain_platform.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the chain runs within its bounds', (tester) async {
    final ChainCheckResult result = await runChainCheck(
      ExampleChainPlatform.fromEnvironment(),
      settings: ChainCheckSettings.fromEnvironment(),
    );
    expect(result.failures, isEmpty);
  }, timeout: const Timeout(Duration(minutes: 120)));
}
