// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The files the model mirror serves: every download of the demo's model
/// catalogues (`tom_media_model_store`'s `MediaModel`s), by the name the
/// store asks a mirror for, with the URL it comes from and the size and
/// SHA-256 the catalogue states.
///
/// The list is `models.json` beside the package's pubspec. It is written
/// from the catalogues themselves by the demo's test
/// `test/server_catalogue_test.dart` (`UPDATE_SERVER_CATALOGUE=true`), which
/// also fails while the two differ, so the server needs none of the
/// catalogues' packages (they are Flutter plugins).
library;

import 'dart:convert';

/// One file the mirror serves.
final class MirrorFile {
  const MirrorFile({
    required this.name,
    required this.url,
    required this.size,
    required this.sha256,
  });

  factory MirrorFile.fromJson(Map<String, Object?> json) => MirrorFile(
    name: json['name']! as String,
    url: Uri.parse(json['url']! as String),
    size: json['size']! as int,
    sha256: json['sha256']! as String,
  );

  /// The name under the mirror's base URL (`silero_vad.onnx`).
  final String name;

  /// Where the file comes from (a sherpa-onnx release file on GitHub).
  final Uri url;

  /// Bytes.
  final int size;

  /// Lower-case hex.
  final String sha256;

  Map<String, Object?> toJson() => {
    'name': name,
    'url': '$url',
    'size': size,
    'sha256': sha256,
  };
}

/// The files of a mirror, by name.
final class MirrorCatalogue {
  MirrorCatalogue(Iterable<MirrorFile> files)
    : files = {for (final MirrorFile f in files) f.name: f};

  /// Reads the JSON list `models.json` holds.
  factory MirrorCatalogue.fromJson(String text) => MirrorCatalogue([
    for (final Object? f in jsonDecode(text) as List<Object?>)
      MirrorFile.fromJson((f! as Map<Object?, Object?>).cast()),
  ]);

  final Map<String, MirrorFile> files;

  /// The file named [name]; null for any other name.
  MirrorFile? operator [](String name) => files[name];
}
