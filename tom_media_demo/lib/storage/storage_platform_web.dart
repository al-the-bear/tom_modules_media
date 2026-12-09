import 'demo_tokens.dart';
import 'storage_settings.dart';
import 'tom_demo_storage.dart';
import 'package:tom_media_demo_kit/tom_media_demo_kit.dart';

/// A browser cannot reach GitHub's API with a token of its own here; the
/// server of `audiovideo22` will.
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
