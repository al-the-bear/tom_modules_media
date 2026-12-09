/// The demo's storage over `tom_core_storage`: the GitHub tier on an
/// in-memory GitHub (`tom_github_api`'s testing double) and the local
/// file system on a temporary folder, the same seam for both.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_storage/github.dart';
import 'package:tom_core_storage/io.dart' show TomLocalFileSystemStorage;
import 'package:tom_core_storage/settings.dart' show TomSecretStore;
import 'package:tom_core_storage/testing.dart';
import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_github_api/testing.dart';
import 'package:tom_github_api/tom_github_api.dart';
import 'package:tom_media_demo/storage/demo_tokens.dart';
import 'package:tom_media_demo/storage/storage_hub.dart';
import 'package:tom_media_demo/storage/storage_settings.dart';
import 'package:tom_media_demo/storage/tom_demo_storage.dart';
import 'package:tom_media_demo_kit/tom_media_demo_kit.dart';
import 'package:tom_media_model/tom_media_model.dart';

const String repo = 'al-the-bear/tom_tsm_demo_vault';
final DateTime at = DateTime.utc(2026, 12, 9, 10, 15, 30);

Uint8List bytesOf(String s) => Uint8List.fromList(utf8.encode(s));

final class _MapSecretStore implements TomSecretStore {
  final Map<String, String> values = {};
  @override
  Future<String?> read(String handle) async => values[handle];
  @override
  Future<void> write(String handle, String secret) async =>
      values[handle] = secret;
  @override
  Future<void> delete(String handle) async => values.remove(handle);
}

/// A storage that takes files of at most [most] bytes.
final class _SmallStorage extends TomMemoryStorage {
  _SmallStorage(super.remote, this.most);
  final int most;
  @override
  int? get maxObjectBytes => most;
}

void main() {
  late Directory temp;
  setUp(() => temp = Directory.systemTemp.createTempSync('demo_storage_'));
  tearDown(() => temp.deleteSync(recursive: true));

  TomDemoStorage demoOver(TomStorage storage, String base) => TomDemoStorage(
    storage: storage,
    base: base,
    description: '$base/',
    device: 'macOS_MacBook_Pro',
    readFile: (String path) => File(path).readAsBytes(),
    keepFetched: (String name, Uint8List bytes) async {
      final File f = File('${temp.path}/fetched_$name');
      await f.writeAsBytes(bytes);
      return f.path;
    },
    clock: () => at,
  );

  final Map<String, (DemoStorage, String Function(String path)?) Function()>
  tiers = {
    'GitHub': () {
      final FakeGitHubServer server = FakeGitHubServer()
        ..commitFiles(repo, {'README.md': 'the demo vault'});
      final TomGitHubStorage gh = TomGitHubStorage.withClient(
        GitHubApiClient(
          token: 'test-token',
          httpClient: server.client,
          baseUrl: FakeGitHubServer.baseUrl,
          minMutativeInterval: Duration.zero,
        ),
      );
      return (
        demoOver(gh, 'github:$repo/$demoStorageFolder'),
        (String path) => server.fileAt(repo, '$demoStorageFolder/$path')!,
      );
    },
    'a folder': () {
      final String base = '${temp.path}/$demoStorageFolder';
      return (
        demoOver(const TomLocalFileSystemStorage(), base),
        (String path) => File('$base/$path').readAsStringSync(),
      );
    },
  };

  for (final MapEntry<
        String,
        (DemoStorage, String Function(String path)?) Function()
      >
      tier
      in tiers.entries) {
    group('over ${tier.key}', () {
      test('a saved report lands at <device>/<date>/<time>_<name>, and a '
          'second save beside it', () async {
        final (DemoStorage s, String Function(String)? read) = tier.value();
        final String where = await s.save('report.md', bytesOf('# Report'));
        expect(
          where,
          endsWith('macOS_MacBook_Pro/2026-12-09/101530_report.md'),
        );
        expect(
          read!('macOS_MacBook_Pro/2026-12-09/101530_report.md'),
          '# Report',
        );
        await s.save('check_RECORD_CHECK.txt', bytesOf('RECORD_CHECK {}'));
        expect(
          read('macOS_MacBook_Pro/2026-12-09/101530_check_RECORD_CHECK.txt'),
          'RECORD_CHECK {}',
        );
        // A save keeps what is there.
        expect(
          read('macOS_MacBook_Pro/2026-12-09/101530_report.md'),
          '# Report',
        );
      });

      test('nothing listed before anything is saved', () async {
        final (DemoStorage s, _) = tier.value();
        expect(await s.listMedia(), isEmpty);
      });

      test('a recording saved from its file is listed among the media and '
          'opens as the same bytes', () async {
        final (DemoStorage s, _) = tier.value();
        final File rec = File('${temp.path}/recording_1.m4a')
          ..writeAsBytesSync(List<int>.generate(5000, (int i) => i % 251));
        await s.saveSource('recording_1.m4a', MediaSource.file(rec.path));
        await s.save('recording_1_analysis.json', bytesOf('{}'));
        final List<String> media = await s.listMedia();
        expect(media, [
          'macOS_MacBook_Pro/2026-12-09/101530_recording_1.m4a',
        ], reason: 'the JSON is no media');
        final MediaSource opened = await s.open(media.single);
        expect(opened, isA<MediaFileSource>());
        expect(
          File((opened as MediaFileSource).path).readAsBytesSync(),
          rec.readAsBytesSync(),
        );
      });
    });
  }

  test('a file larger than the storage takes is refused with the reason, '
      'before anything is sent', () async {
    final TomMemoryRemote remote = TomMemoryRemote();
    final DemoStorage s = demoOver(_SmallStorage(remote, 1024), 'mem:demo');
    expect(
      () => s.save('long.wav', Uint8List(3 * 1048576)),
      throwsA(
        isA<StateError>().having(
          (StateError e) => e.message,
          'message',
          contains('long.wav is 3.0 MB'),
        ),
      ),
    );
    expect(remote.commits, isEmpty);
  });

  test('the token is kept in the secret store, listed without its secret, '
      'and forgotten', () async {
    final _MapSecretStore store = _MapSecretStore();
    final DemoTokens tokens = DemoTokens(store);
    expect(await tokens.tokenFor('github.com'), isNull);
    expect(await tokens.listTokens(), isEmpty);
    await tokens.storeToken(
      const TomToken(host: 'github.com', secret: 's3cret', account: 'me'),
    );
    expect((await tokens.tokenFor('github.com'))!.secret, 's3cret');
    expect(await tokens.listTokens(), [
      const TomTokenListing(host: 'github.com', account: 'me'),
    ]);
    expect(store.values.keys, ['token.github.com']);
    await tokens.revokeToken('github.com');
    expect(store.values, isEmpty);
  });

  test('the settings keep the place, and a repository must read as '
      'owner/name', () {
    const StorageSettings s = StorageSettings();
    expect(s.repository, repo);
    expect(s.kind, StorageKind.github);
    final StorageSettings f = s.copyWith(
      kind: StorageKind.folder,
      folder: '/x',
    );
    expect(StorageSettings.fromJson(f.toJson()).folder, '/x');
    expect(StorageSettings.fromJson(f.toJson()).kind, StorageKind.folder);
    expect(s.copyWith(repository: 'no-slash').repositoryValid, isFalse);
    expect(StorageSettings.fromJson(const {}).repository, repo);
  });

  test("the device's folder is its platform and model", () {
    expect(
      deviceFolderName(
        const DemoDevice(
          platform: 'macOS',
          osVersion: '15',
          model: 'MacBook Pro (16-inch, 2021)',
          processors: 10,
          memoryBytes: 1,
          appName: 'x',
          appVersion: '1',
        ),
      ),
      'macOS_MacBook_Pro_16_inch_2021',
    );
  });
}
