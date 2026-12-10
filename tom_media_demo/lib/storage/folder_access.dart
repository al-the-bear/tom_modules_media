/// Keeping a picked folder across starts. The macOS app is sandboxed: a
/// folder picked with the dialog may be used until the app ends, and a
/// security-scoped bookmark of it gives the permission back at the next
/// start. Windows and Linux have no sandbox and need none.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// A folder found again from its bookmark, its access started.
final class ResolvedFolder {
  const ResolvedFolder({required this.path, this.renewedBookmark});

  /// Where the folder is now (it may have been moved or renamed).
  final String path;

  /// A new bookmark where the old one was stale; null where it still holds.
  final String? renewedBookmark;
}

/// Makes and resolves bookmarks of picked folders.
abstract interface class FolderAccess {
  /// A bookmark of [path] (base64), or null where the platform needs none.
  Future<String?> bookmark(String path);

  /// The folder [bookmark] names, its access started; null when it no
  /// longer resolves (the folder is gone, or the bookmark is not
  /// readable).
  Future<ResolvedFolder?> resolve(String bookmark);

  /// Gives up the access [resolve] started for [path].
  Future<void> stopAccessing(String path);
}

/// The platform's [FolderAccess]: the runner's channel on macOS, none
/// elsewhere.
FolderAccess platformFolderAccess() =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS
    ? const ChannelFolderAccess()
    : const NoFolderAccess();

/// Where no bookmark is needed: none is made, and none resolves.
final class NoFolderAccess implements FolderAccess {
  const NoFolderAccess();

  @override
  Future<String?> bookmark(String path) async => null;

  @override
  Future<ResolvedFolder?> resolve(String bookmark) async => null;

  @override
  Future<void> stopAccessing(String path) async {}
}

/// The macOS runner's security-scoped bookmarks
/// (`FolderBookmarks` in `macos/Runner/MainFlutterWindow.swift`), over the channel [name].
final class ChannelFolderAccess implements FolderAccess {
  const ChannelFolderAccess();

  static const String name = 'dev.tom.media.demo/folder_bookmarks';
  static const MethodChannel _channel = MethodChannel(name);

  @override
  Future<String?> bookmark(String path) async {
    final Uint8List? data = await _channel.invokeMethod<Uint8List>('bookmark', {
      'path': path,
    });
    return data == null ? null : base64Encode(data);
  }

  @override
  Future<ResolvedFolder?> resolve(String bookmark) async {
    final Map<Object?, Object?>? r = await _channel
        .invokeMethod<Map<Object?, Object?>>('resolve', {
          'bookmark': base64Decode(bookmark),
        });
    if (r == null) return null;
    final Uint8List? renewed = r['renewed'] as Uint8List?;
    return ResolvedFolder(
      path: r['path']! as String,
      renewedBookmark: renewed == null ? null : base64Encode(renewed),
    );
  }

  @override
  Future<void> stopAccessing(String path) =>
      _channel.invokeMethod<void>('stop', {'path': path});
}
