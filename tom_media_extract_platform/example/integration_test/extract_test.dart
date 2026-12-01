/// Sound and frames out of the fixtures and two recordings with the real
/// platform decoders, verified by the tone, the ranges and the frame
/// numbers.
///
/// `flutter test integration_test -d macos` (or `-d <device>`).
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tom_media_extract_platform/tom_media_extract_platform.dart';
import 'package:tom_media_extract_platform_example/check.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('every fixture gives its sound and frames', (tester) async {
    final ExtractionCheck check = await runExtractionCheck(
      PlatformMediaExtractor(),
    );
    // ignore: avoid_print
    print('EXTRACT_CHECK ${jsonEncode(check.report)}');
    expect(check.failures, isEmpty);
  }, timeout: const Timeout(Duration(minutes: 10)));
}
