// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// What the demo's storage needs in a browser, done here with the server's
/// GitHub credential: the files of one folder of one repository listed,
/// read, written and removed. The browser names paths inside that folder
/// only; the token never leaves the server.
library;

import 'dart:typed_data';

import 'package:tom_core_storage/tom_core_storage.dart';

/// A request the storage refuses: a path outside the folder, a file too
/// large; [status] is the HTTP status it answers.
final class DemoStorageRefused implements Exception {
  const DemoStorageRefused(this.status, this.message);

  final int status;
  final String message;

  @override
  String toString() => message;
}

/// The extensions of the media files [DemoStorageApi.listMedia] lists (the
/// demo kit's `demoMediaExtensions`).
const Set<String> demoMediaExtensions = {
  'wav', 'flac', 'mp3', 'm4a', 'aac', 'ogg', 'opus', 'webm', //
  'mp4', 'mov', 'mkv', 'm4v', '3gp',
};

final RegExp _segment = RegExp(r'^[A-Za-z0-9_][A-Za-z0-9._-]*$');

/// The folder [base] of [storage] (`github:<owner>/<repo>/tom_media_demo`).
final class DemoStorageApi {
  DemoStorageApi({
    required this.storage,
    required this.repository,
    required this.folder,
  });

  final TomStorage storage;

  /// `owner/name`.
  final String repository;

  /// The folder in the repository every path is inside.
  final String folder;

  String get base => 'github:$repository/$folder';

  /// The place in words.
  String get description => 'GitHub $repository, $folder/';

  /// The largest file a write takes, the backend's limit.
  int? get maxObjectBytes => storage.maxObjectBytes;

  Map<String, Object?> info() => {
    'description': description,
    'repository': repository,
    'folder': folder,
    'maxObjectBytes': ?maxObjectBytes,
  };

  /// [path] checked: relative, `/`-separated, each segment letters, digits,
  /// `.`, `_` and `-`, none starting with a dot.
  static String checkPath(String? path) {
    if (path == null || path.isEmpty) {
      throw const DemoStorageRefused(400, 'a path is needed');
    }
    final List<String> segments = path.split('/');
    if (segments.length > 8 || !segments.every(_segment.hasMatch)) {
      throw DemoStorageRefused(400, 'not a path inside the folder: $path');
    }
    return path;
  }

  /// Every file in the folder.
  Future<List<String>> list() async {
    final List<TomStorageEntry> entries;
    try {
      entries = await storage.list(base);
    } on TomContainerNotFoundException {
      return const [];
    }
    return [
      for (final TomStorageEntry e in entries)
        if (e.isFile) e.path,
    ]..sort();
  }

  /// The media files in the folder.
  Future<List<String>> listMedia() async => [
    for (final String path in await list())
      if (_isMedia(path)) path,
  ];

  static bool _isMedia(String path) {
    final int dot = path.lastIndexOf('.');
    return dot > 0 &&
        demoMediaExtensions.contains(path.substring(dot + 1).toLowerCase());
  }

  Future<Uint8List> read(String? path) async {
    final String checked = checkPath(path);
    try {
      return await storage.readBytes('$base/$checked');
    } on TomContainerNotFoundException {
      throw DemoStorageRefused(404, 'no file $checked');
    }
  }

  /// Writes [bytes] as [path]: one commit against the folder's head, tried
  /// again when another write moved it.
  Future<void> write(String? path, Uint8List bytes) async {
    final String checked = checkPath(path);
    final int? most = maxObjectBytes;
    if (most != null && bytes.length > most) {
      throw DemoStorageRefused(
        413,
        '$checked is ${(bytes.length / 1048576).toStringAsFixed(1)} MB; '
        '$description takes files up to ${(most / 1048576).round()} MB',
      );
    }
    for (int attempt = 0; ; attempt++) {
      final String? head = await storage.headOf(base);
      try {
        await storage.commit(
          base,
          TomChangeset(writes: {checked: bytes}),
          expectedHead: head,
          message: 'tom_media_demo (web): $checked',
        );
        return;
      } on TomCasConflictException {
        if (attempt >= 2) rethrow;
      }
    }
  }

  /// Removes the file [path].
  Future<void> delete(String? path) async {
    final String checked = checkPath(path);
    try {
      await storage.delete('$base/$checked');
    } on TomContainerNotFoundException {
      throw DemoStorageRefused(404, 'no file $checked');
    }
  }
}
