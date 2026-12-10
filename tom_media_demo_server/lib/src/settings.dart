// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The server's own settings: the `mediaDemo:` section of its
/// configuration, beside `tom_core_server`'s keys (`port`, `host`, ...).
library;

import 'dart:io';

/// A setting that cannot be read.
final class MediaDemoSettingsException implements Exception {
  const MediaDemoSettingsException(this.key, this.message);

  final String key;
  final String message;

  @override
  String toString() => 'mediaDemo.$key: $message';
}

/// The repository the demo saves into unless another is named: the Tom
/// Secrets Manager's public demo repository (AV-12, `audiovideo21`).
const String mediaDemoDefaultRepository = 'al-the-bear/tom_tsm_demo_vault';

/// The folder every path is inside, as on the other platforms.
const String mediaDemoDefaultFolder = 'tom_media_demo';

final RegExp _repository = RegExp(r'^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$');

final class MediaDemoSettings {
  const MediaDemoSettings({
    this.repository = mediaDemoDefaultRepository,
    this.folder = mediaDemoDefaultFolder,
    this.webRoot = 'web',
    this.cacheDirectory = 'models',
    this.catalogue = 'models.json',
    this.tokenFile,
    this.prefetch = true,
  });

  /// The `mediaDemo:` section [map] (null: every default).
  factory MediaDemoSettings.fromMap(Map<Object?, Object?>? map) {
    final Map<Object?, Object?> m = map ?? const {};
    const MediaDemoSettings d = MediaDemoSettings();
    String text(String key, String def) {
      final Object? v = m[key];
      if (v == null) return def;
      if (v is String && v.trim().isNotEmpty) return v.trim();
      throw MediaDemoSettingsException(key, 'a text is expected, not "$v"');
    }

    final String repository = text('repository', d.repository);
    if (!_repository.hasMatch(repository)) {
      throw MediaDemoSettingsException(
        'repository',
        '"$repository" is not owner/name',
      );
    }
    final Object? prefetch = m['prefetch'];
    return MediaDemoSettings(
      repository: repository,
      folder: text('folder', d.folder),
      webRoot: text('webRoot', d.webRoot),
      cacheDirectory: text('cacheDirectory', d.cacheDirectory),
      catalogue: text('catalogue', d.catalogue),
      tokenFile: m['tokenFile'] == null ? null : text('tokenFile', ''),
      prefetch: switch (prefetch) {
        null => d.prefetch,
        final bool b => b,
        'true' => true,
        'false' => false,
        _ => throw MediaDemoSettingsException(
          'prefetch',
          'true or false is expected, not "$prefetch"',
        ),
      },
    );
  }

  /// `owner/name` of the repository the storage endpoints work in.
  final String repository;

  /// The folder of [repository] every path is inside.
  final String folder;

  /// The demo's web build (`flutter build web`), served at `/`.
  final String webRoot;

  /// Where the mirror keeps the verified model files.
  final String cacheDirectory;

  /// The mirror's list of files (`models.json`).
  final String catalogue;

  /// A file holding the GitHub token (the environment's `GITHUB_TOKEN` when
  /// null). Its content is never logged or sent.
  final String? tokenFile;

  /// Whether every model file is fetched at start, so a browser never waits
  /// for GitHub.
  final bool prefetch;

  /// The GitHub token: [tokenFile]'s content, else `GITHUB_TOKEN` from
  /// [environment]; null when neither holds one.
  String? token([Map<String, String>? environment]) {
    final String? file = tokenFile;
    if (file != null) {
      final File f = File(file);
      if (!f.existsSync()) {
        throw MediaDemoSettingsException(
          'tokenFile',
          'the file ${f.path} does not exist',
        );
      }
      final String t = f.readAsStringSync().trim();
      return t.isEmpty ? null : t;
    }
    final String? t = (environment ?? Platform.environment)['GITHUB_TOKEN']
        ?.trim();
    return t == null || t.isEmpty ? null : t;
  }
}
