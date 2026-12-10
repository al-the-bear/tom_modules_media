/// The macOS runner's security-scoped bookmarks, through the real channel:
/// a folder is bookmarked, the bookmark resolved as at the next start, its
/// access started, and the folder listed and saved into through the hub.
///
/// A sandboxed test cannot pick a folder with the dialog, so the folder is
/// one the app may always reach (its temporary folder); that a folder
/// picked elsewhere comes back after a restart is checked by hand
/// (README, Opening and saving).
///
/// `flutter test integration_test/folder_bookmark_test.dart -d macos`
library;

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:tom_media_demo/storage/folder_access.dart';
import 'package:tom_media_demo/storage/storage_hub.dart';
import 'package:tom_media_demo/storage/storage_platform.dart';
import 'package:tom_media_demo/storage/storage_settings.dart';
import 'package:tom_media_demo_kit/tom_media_demo_kit.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a bookmarked folder is resolved, listed and saved into', (
    tester,
  ) async {
    if (defaultTargetPlatform != TargetPlatform.macOS) {
      markTestSkipped('security-scoped bookmarks are macOS only');
      return;
    }
    final Directory folder = Directory(
      '${(await getTemporaryDirectory()).path}/bookmark_test',
    )..createSync(recursive: true);
    addTearDown(() => folder.deleteSync(recursive: true));
    File('${folder.path}/$demoStorageFolder/mac/2026-12-10/120000_take.wav')
      ..createSync(recursive: true)
      ..writeAsBytesSync([1, 2, 3]);

    // Picked: the hub keeps a bookmark beside the path.
    final StorageHub first = StorageHub(
      device: 'mac',
      settings: const StorageSettings(kind: StorageKind.folder),
      folderAccess: platformFolderAccess(),
      create: (StorageSettings s) => null,
    );
    await first.useFolder(folder.path);
    final String? bookmark = first.settings.folderBookmark;
    expect(bookmark, isNotNull);
    expect(bookmark!.length, greaterThan(100));

    // The next start: the bookmark resolves to the folder, its access
    // started, and the folder storage lists and saves.
    final StorageHub next = StorageHub(
      device: 'mac',
      tokens: createDemoTokens(),
      settings: first.settings,
      folderAccess: platformFolderAccess(),
    );
    await next.restoreFolder();
    expect(next.folderNotice, isNull);
    expect(
      Directory(next.settings.folder!).resolveSymbolicLinksSync(),
      folder.resolveSymbolicLinksSync(),
    );
    final DemoStorage storage = next.storage!;
    expect(await storage.listMedia(), ['mac/2026-12-10/120000_take.wav']);
    final String where = await storage.save(
      'report.md',
      Uint8List.fromList('# report'.codeUnits),
    );
    // ignore: avoid_print
    print('DEMO_BOOKMARK listed, saved $where');
    next.dispose();

    // A bookmark that does not resolve clears the folder, saying so.
    final StorageHub broken = StorageHub(
      device: 'mac',
      settings: first.settings.withFolder(folder.path, bookmark: 'AAAA'),
      folderAccess: platformFolderAccess(),
    );
    await broken.restoreFolder();
    expect(broken.settings.folder, isNull);
    expect(broken.folderNotice, contains('pick it again'));
  });
}
