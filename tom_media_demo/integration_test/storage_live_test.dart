/// The demo's storage against the real GitHub repository and a folder on
/// this device, through the platform's secret store, as the app uses them.
///
/// Runs only with a token (it saves into the repository, then removes what
/// it saved):
///
/// ```text
/// flutter test integration_test/storage_live_test.dart -d macos \
///   --dart-define-from-file=<a file holding {"DEMO_GITHUB_TOKEN": "..."}>
/// ```
///
/// The folder half runs on the desktop only; a phone saves on GitHub.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_media_demo/device.dart';
import 'package:tom_media_demo/storage/demo_tokens.dart';
import 'package:tom_media_demo/storage/storage_hub.dart';
import 'package:tom_media_demo/storage/storage_platform.dart';
import 'package:tom_media_demo/storage/storage_settings.dart';
import 'package:tom_media_demo/storage/tom_demo_storage.dart';
import 'package:tom_media_model/tom_media_model.dart';

const String token = String.fromEnvironment('DEMO_GITHUB_TOKEN');

/// Saves a report and a recording, lists the recording among the media,
/// opens it back, and removes both; prints where they went.
Future<void> roundTrip(TomDemoStorage s, String what) async {
  final String stamp = DateTime.now().microsecondsSinceEpoch.toString();
  final Uint8List wav = _silentWav();
  final String reportWhere = await s.save(
    'live_${stamp}_report.md',
    Uint8List.fromList(utf8.encode('# Live check $stamp')),
  );
  final String wavWhere = await s.save('live_$stamp.wav', wav);
  // ignore: avoid_print
  print('DEMO_STORAGE $what saved $reportWhere and $wavWhere');
  final String wavPath = wavWhere.substring(s.description.length);
  final String reportPath = reportWhere.substring(s.description.length);
  final List<String> media = await s.listMedia();
  expect(media, contains(wavPath), reason: what);
  expect(media, isNot(contains(reportPath)), reason: 'a report is no media');
  final MediaSource opened = await s.open(wavPath);
  expect(
    File((opened as MediaFileSource).path).readAsBytesSync(),
    wav,
    reason: what,
  );
  // Removed again, each file as a container of its own (a commit that
  // empties the folder is refused): the repository is public and the files
  // are tests.
  for (final String path in [wavPath, reportPath]) {
    await s.storage.delete('${s.base}/$path');
  }
  expect(await s.listMedia(), isNot(contains(wavPath)), reason: what);
  // ignore: avoid_print
  print('DEMO_STORAGE $what listed, opened and removed $wavPath');
}

/// A second of silence, 16 kHz mono 16-bit.
Uint8List _silentWav() {
  const int n = 16000;
  final ByteData b = ByteData(44 + 2 * n);
  void s(int at, String v) {
    for (int i = 0; i < 4; i++) {
      b.setUint8(at + i, v.codeUnitAt(i));
    }
  }

  s(0, 'RIFF');
  b.setUint32(4, 36 + 2 * n, Endian.little);
  s(8, 'WAVE');
  s(12, 'fmt ');
  b.setUint32(16, 16, Endian.little);
  b.setUint16(20, 1, Endian.little);
  b.setUint16(22, 1, Endian.little);
  b.setUint32(24, 16000, Endian.little);
  b.setUint32(28, 32000, Endian.little);
  b.setUint16(32, 2, Endian.little);
  b.setUint16(34, 16, Endian.little);
  s(36, 'data');
  b.setUint32(40, 2 * n, Endian.little);
  return b.buffer.asUint8List();
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'open and save on GitHub (and on the desktop in a folder) through the '
    'secret store',
    (tester) async {
      final DemoTokens tokens = createDemoTokens()!;
      await tokens.storeToken(
        const TomToken(host: 'github.com', secret: token),
      );
      try {
        final String device = deviceFolderName(await readDevice());
        final StorageHub hub = StorageHub(device: device, tokens: tokens);
        await roundTrip(hub.storage! as TomDemoStorage, 'GitHub');
        if (foldersAllowed) {
          final Directory dir = Directory(
            '${(await getTemporaryDirectory()).path}/demo_live_folder',
          )..createSync(recursive: true);
          await hub.update(
            hub.settings.copyWith(kind: StorageKind.folder, folder: dir.path),
          );
          await roundTrip(hub.storage! as TomDemoStorage, 'a folder');
          dir.deleteSync(recursive: true);
        } else {
          // ignore: avoid_print
          print('DEMO_STORAGE no folder on this platform: GitHub only');
        }
      } finally {
        // The person sets the token in the app; a test leaves none behind.
        await tokens.revokeToken('github.com');
      }
    },
    skip: token.isEmpty,
    timeout: const Timeout(Duration(minutes: 5)),
  );
}
