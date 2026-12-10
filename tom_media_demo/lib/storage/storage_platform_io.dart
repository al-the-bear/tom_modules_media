import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:tom_core_storage/github.dart' show TomGitHubStorage;
import 'package:tom_core_storage/io.dart' show TomLocalFileSystemStorage;
import 'package:tom_credentials_ui/desktop.dart' show TomPlatformSecretStore;
import 'package:tom_media_demo_kit/tom_media_demo_kit.dart';

import 'demo_tokens.dart';
import 'storage_settings.dart';
import 'tom_demo_storage.dart';

bool get storageAvailable => true;

/// A folder picked with the platform's dialog: desktop only; a phone saves
/// on GitHub (AV-12).
bool get foldersAllowed =>
    Platform.isMacOS || Platform.isWindows || Platform.isLinux;

/// The token in the platform's secret store.
DemoTokens? createDemoTokens() =>
    DemoTokens(const TomPlatformSecretStore(keyPrefix: 'dev.tom.media.demo.'));

/// One GitHub backend per repository for the run: it keeps what it read.
final Map<String, TomGitHubStorage> _github = {};

/// The storage [settings] name; null while they name none usable (an
/// invalid repository, no folder picked, a folder on a phone).
DemoStorage? createDemoStorage(
  StorageSettings settings, {
  required DemoTokens tokens,
  required String device,
  TokenGuard? guard,
}) {
  switch (settings.kind) {
    case StorageKind.github:
      if (!settings.repositoryValid) return null;
      return TomDemoStorage(
        storage: _github[settings.repository] ??= TomGitHubStorage(
          tokens: tokens,
        ),
        base: 'github:${settings.repository}/$demoStorageFolder',
        description: 'GitHub ${settings.repository}, $demoStorageFolder/',
        device: device,
        readFile: _readFile,
        keepFetched: _keepFetched,
        guard: guard,
      );
    case StorageKind.folder:
      final String? folder = settings.folder;
      if (!foldersAllowed || folder == null) return null;
      final String base = p.join(folder, demoStorageFolder);
      return TomDemoStorage(
        storage: const TomLocalFileSystemStorage(),
        base: base,
        description: '$base${Platform.pathSeparator}',
        device: device,
        readFile: _readFile,
        keepFetched: _keepFetched,
        guard: guard,
      );
  }
}

Future<Uint8List> _readFile(String path) => File(path).readAsBytes();

/// Fetched files go to the application's temporary folder.
Future<String> _keepFetched(String name, Uint8List bytes) async {
  final Directory dir = Directory(
    p.join((await getTemporaryDirectory()).path, 'tom_media_demo_fetched'),
  );
  await dir.create(recursive: true);
  final File f = File(p.join(dir.path, name));
  await f.writeAsBytes(bytes, flush: true);
  return f.path;
}

/// A native platform reaches GitHub itself: no server storage.
Future<DemoStorage?> openServerStorage(String device) async => null;
