import 'demo_tokens.dart';
import 'server_storage.dart';
import 'storage_settings.dart';
import 'tom_demo_storage.dart';
import 'package:tom_media_demo_kit/tom_media_demo_kit.dart';

/// A browser holds no GitHub token: it saves through the demo server
/// (`tom_media_demo_server`) that served the page, see
/// [openServerStorage].
bool get storageAvailable => false;

/// No folder on this device in a browser.
bool get foldersAllowed => false;

DemoTokens? createDemoTokens() => null;

DemoStorage? createDemoStorage(
  StorageSettings settings, {
  required DemoTokens tokens,
  required String device,
  TokenGuard? guard,
}) => null;

/// The demo server's storage at the page's own origin, when the page was
/// served by it; null otherwise.
Future<DemoStorage?> openServerStorage(String device) =>
    ServerDemoStorage.probe(ServerDemoStorage.apiOf(Uri.base), device: device);
