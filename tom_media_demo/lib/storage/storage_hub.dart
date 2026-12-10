/// The demo's storage as the screens see it: the settings, the token
/// keeper and the storage they name, which changes as the settings do.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:tom_credentials_ui/tom_credentials_ui.dart'
    show withTomTokenFlow;
import 'package:tom_media_demo_kit/tom_media_demo_kit.dart';

import '../session_store.dart';
import 'demo_tokens.dart';
import 'folder_access.dart';
import 'storage_platform.dart';
import 'storage_settings.dart';

/// This device's folder in the storage: its platform and model, as the
/// report file names have them (`macOS_MacBook_Pro_16_inch_2021`).
String deviceFolderName(DemoDevice device) => [device.platform, ?device.model]
    .join('_')
    .replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_')
    .replaceAll(RegExp(r'^_+|_+$'), '');

final class StorageHub extends ChangeNotifier {
  StorageHub({
    required this.device,
    this.tokens,
    this.store,
    StorageSettings settings = const StorageSettings(),
    DemoStorage? Function(StorageSettings settings)? create,
    this.throughServer = false,
    FolderAccess? folderAccess,
  }) : _settings = settings,
       _create = create,
       folderAccess = folderAccess ?? const NoFolderAccess();

  /// The settings kept by [store] earlier, or the defaults.
  static Future<StorageHub> open(DemoDevice device) async {
    final SessionStore? store = await SessionStore.named(
      'storage_settings.json',
    );
    StorageSettings settings = const StorageSettings();
    final String? text = await store?.read();
    if (text != null) {
      try {
        settings = StorageSettings.fromJson(
          (jsonDecode(text) as Map<Object?, Object?>).cast(),
        );
      } on FormatException {
        // Settings that no longer read are the defaults again.
      }
    }
    final String folder = deviceFolderName(device);
    // A browser saves through the server that served the page, when one did.
    final DemoStorage? server = await openServerStorage(folder);
    if (server != null) {
      return StorageHub(
        device: folder,
        store: store,
        settings: settings,
        create: (_) => server,
        throughServer: true,
      );
    }
    final StorageHub hub = StorageHub(
      device: folder,
      tokens: createDemoTokens(),
      store: store,
      settings: settings,
      folderAccess: platformFolderAccess(),
    );
    await hub.restoreFolder();
    return hub;
  }

  /// This device's folder name.
  final String device;

  /// Whether the storage is the demo server's (a browser's page served by
  /// it): no token and no choice here.
  final bool throughServer;

  /// The token keeper; null where the platform has no storage (a browser).
  final DemoTokens? tokens;
  final SessionStore? store;
  final DemoStorage? Function(StorageSettings settings)? _create;
  StorageSettings _settings;

  /// Where a storage call asks for a token: the app's navigator. Without
  /// one (a test) the call fails as the backend does.
  GlobalKey<NavigatorState>? navigator;

  StorageSettings get settings => _settings;

  /// Makes and resolves the bookmark of a picked folder (macOS).
  final FolderAccess folderAccess;

  /// The folder whose access [restoreFolder] started, given up when
  /// another is picked or the hub goes.
  String? _accessed;

  /// What the Storage page says about the picked folder, when something
  /// happened to it (its bookmark no longer resolved); null otherwise.
  String? get folderNotice => _folderNotice;
  String? _folderNotice;

  /// Gives the folder of the settings back after a start: resolves its
  /// bookmark and starts accessing it, before any folder storage is made.
  /// A stale bookmark is made again from where the folder is now; one that
  /// no longer resolves clears the folder and says so ([folderNotice]).
  Future<void> restoreFolder() async {
    final String? folder = _settings.folder;
    final String? bookmark = _settings.folderBookmark;
    if (folder == null || bookmark == null) return;
    ResolvedFolder? found;
    try {
      found = await folderAccess.resolve(bookmark);
    } on Object {
      found = null;
    }
    if (found == null) {
      _folderNotice =
          'The folder $folder can no longer be opened (it was moved, '
          'deleted or its permission withdrawn): pick it again.';
      await update(_settings.withFolder(null));
      return;
    }
    _accessed = found.path;
    if (found.path != folder || found.renewedBookmark != null) {
      await update(
        _settings.withFolder(
          found.path,
          bookmark: found.renewedBookmark ?? bookmark,
        ),
      );
    }
  }

  /// Takes [path] as the picked folder: keeps a bookmark of it where the
  /// platform needs one, and gives up the access to the folder before.
  Future<void> useFolder(String path) async {
    final String? before = _accessed;
    _accessed = null;
    if (before != null && before != path) {
      await folderAccess.stopAccessing(before);
    }
    String? bookmark;
    try {
      bookmark = await folderAccess.bookmark(path);
    } on Object {
      bookmark = null;
    }
    _folderNotice = null;
    await update(_settings.withFolder(path, bookmark: bookmark));
  }

  @override
  void dispose() {
    final String? accessed = _accessed;
    if (accessed != null) unawaited(folderAccess.stopAccessing(accessed));
    super.dispose();
  }

  /// Whether this platform has storage at all.
  bool get available => _create != null || tokens != null;

  /// Whether a folder on this device may be picked (desktop).
  bool get folders => foldersAllowed;

  /// The storage the settings name, or null while they name none.
  DemoStorage? get storage {
    final DemoStorage? Function(StorageSettings)? create = _create;
    if (create != null) return create(_settings);
    final DemoTokens? t = tokens;
    if (t == null) return null;
    return createDemoStorage(
      _settings,
      tokens: t,
      device: device,
      guard: _guard,
    );
  }

  Future<T> _guard<T>(Future<T> Function() action) async {
    final BuildContext? context = navigator?.currentContext;
    if (context == null || tokens == null) return action();
    final T? done = await withTomTokenFlow<T>(
      context,
      keeper: tokens,
      action: action,
    );
    if (done == null) throw StateError('no GitHub token was given');
    return done;
  }

  Future<void> update(StorageSettings settings) async {
    _settings = settings;
    notifyListeners();
    await store?.write(jsonEncode(settings.toJson()));
  }
}
