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
  }) : _settings = settings,
       _create = create;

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
    return StorageHub(
      device: folder,
      tokens: createDemoTokens(),
      store: store,
      settings: settings,
    );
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
