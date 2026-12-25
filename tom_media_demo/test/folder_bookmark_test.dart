// Keeping a picked folder across starts on macOS: the settings keep the
// bookmark beside the path, the hub resolves it at start (renewing a stale
// one, clearing a folder whose bookmark no longer resolves and saying so),
// and gives up the access when another folder is picked.

import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_media_demo/pages/storage_page.dart';
import 'package:tom_media_demo/session_store.dart';
import 'package:tom_media_demo/storage/folder_access.dart';
import 'package:tom_media_demo/storage/storage_hub.dart';
import 'package:tom_media_demo/storage/storage_settings.dart';

/// A [FolderAccess] that answers what a test says and records the calls.
final class _FakeAccess implements FolderAccess {
  _FakeAccess({this.resolved});

  ResolvedFolder? resolved;
  final List<String> calls = [];

  @override
  Future<String?> bookmark(String path) async {
    calls.add('bookmark $path');
    return base64Encode(utf8.encode('bm:$path'));
  }

  @override
  Future<ResolvedFolder?> resolve(String bookmark) async {
    calls.add('resolve ${utf8.decode(base64Decode(bookmark))}');
    return resolved;
  }

  @override
  Future<void> stopAccessing(String path) async => calls.add('stop $path');
}

/// A [SessionStore] over a file in a temporary folder.
SessionStore _tempStore() => SessionStore(
  File('${Directory.systemTemp.createTempSync('bookmark_test').path}/s.json'),
);

String _bm(String path) => base64Encode(utf8.encode('bm:$path'));

StorageSettings _picked(String path) => StorageSettings(
  kind: StorageKind.folder,
  folder: path,
  folderBookmark: _bm(path),
);

void main() {
  group('the settings', () {
    test('keep the bookmark beside the path, and read it back', () {
      final StorageSettings s = _picked('/Users/me/Media');
      final Map<String, Object?> json = s.toJson();
      expect(json['folder'], '/Users/me/Media');
      expect(json['folderBookmark'], _bm('/Users/me/Media'));
      final StorageSettings back = StorageSettings.fromJson(
        (jsonDecode(jsonEncode(json)) as Map<Object?, Object?>).cast(),
      );
      expect(back.folder, '/Users/me/Media');
      expect(back.folderBookmark, _bm('/Users/me/Media'));
    });

    test('a new folder does not keep the old bookmark; no folder, none', () {
      final StorageSettings s = _picked('/a');
      expect(s.copyWith(repository: 'o/r').folderBookmark, _bm('/a'));
      expect(s.copyWith(folder: '/b').folderBookmark, isNull);
      expect(s.withFolder(null).folder, isNull);
      expect(s.withFolder(null).folderBookmark, isNull);
      expect(s.withFolder('/c', bookmark: 'x').folderBookmark, 'x');
      expect(
        const StorageSettings().toJson().containsKey('folderBookmark'),
        isFalse,
      );
    });
  });

  group('the hub at start', () {
    test('resolves the bookmark and starts the access', () async {
      final _FakeAccess access = _FakeAccess(
        resolved: const ResolvedFolder(path: '/a'),
      );
      final SessionStore store = _tempStore();
      final StorageHub hub = StorageHub(
        device: 'd',
        store: store,
        settings: _picked('/a'),
        folderAccess: access,
      );
      await hub.restoreFolder();
      expect(access.calls, ['resolve bm:/a']);
      expect(hub.settings.folder, '/a');
      expect(hub.folderNotice, isNull);
      expect(
        await store.read(),
        isNull,
        reason: 'nothing changed, nothing written',
      );
    });

    test('a stale bookmark is renewed, a moved folder followed', () async {
      final SessionStore store = _tempStore();
      final StorageHub hub = StorageHub(
        device: 'd',
        store: store,
        settings: _picked('/a'),
        folderAccess: _FakeAccess(
          resolved: const ResolvedFolder(
            path: '/moved',
            renewedBookmark: 'NEW',
          ),
        ),
      );
      await hub.restoreFolder();
      expect(hub.settings.folder, '/moved');
      expect(hub.settings.folderBookmark, 'NEW');
      final Map<Object?, Object?> kept =
          jsonDecode((await store.read())!) as Map<Object?, Object?>;
      expect(kept['folder'], '/moved');
      expect(kept['folderBookmark'], 'NEW');
    });

    test(
      'a bookmark that no longer resolves clears the folder, saying so',
      () async {
        final SessionStore store = _tempStore();
        final StorageHub hub = StorageHub(
          device: 'd',
          store: store,
          settings: _picked('/gone'),
          folderAccess: _FakeAccess(),
        );
        await hub.restoreFolder();
        expect(hub.settings.folder, isNull);
        expect(hub.settings.folderBookmark, isNull);
        expect(hub.settings.kind, StorageKind.folder);
        expect(hub.folderNotice, contains('/gone'));
        expect(hub.folderNotice, contains('pick it again'));
        expect(jsonDecode((await store.read())!), isNot(contains('folder')));
      },
    );

    test(
      'a folder without a bookmark (Windows, Linux) is left as it is',
      () async {
        final _FakeAccess access = _FakeAccess();
        final StorageHub hub = StorageHub(
          device: 'd',
          settings: const StorageSettings(
            kind: StorageKind.folder,
            folder: 'C:\\Media',
          ),
          folderAccess: access,
        );
        await hub.restoreFolder();
        expect(access.calls, isEmpty);
        expect(hub.settings.folder, 'C:\\Media');
      },
    );
  });

  test('picking another folder gives up the access to the one before and '
      'keeps the new bookmark', () async {
    final _FakeAccess access = _FakeAccess(
      resolved: const ResolvedFolder(path: '/a'),
    );
    final StorageHub hub = StorageHub(
      device: 'd',
      settings: _picked('/a'),
      folderAccess: access,
    );
    await hub.restoreFolder();
    await hub.useFolder('/b');
    expect(access.calls, ['resolve bm:/a', 'stop /a', 'bookmark /b']);
    expect(hub.settings.folder, '/b');
    expect(hub.settings.folderBookmark, _bm('/b'));
  });

  testWidgets('the Storage page says when the folder had to be cleared', (
    WidgetTester tester,
  ) async {
    final StorageHub hub = StorageHub(
      device: 'd',
      settings: _picked('/Volumes/Stick/Media'),
      folderAccess: _FakeAccess(),
      create: (_) => null,
    );
    await hub.restoreFolder();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: StoragePage(hub: hub)),
      ),
    );
    await tester.pumpAndSettle();
    final Finder notice = find.byKey(const Key('storage-folder-notice'));
    expect(notice, findsOneWidget);
    expect(
      tester.widget<Text>(notice).data,
      contains('/Volumes/Stick/Media can no longer be opened'),
    );
  });
}
