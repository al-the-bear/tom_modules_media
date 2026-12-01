/// What a model is: its files, where they come from, and its licence.
library;

import 'package:tom_media_model/tom_media_model.dart';

/// A model an engine opens: an id, what it is for, the files it consists of
/// and where they are downloaded from, and the licence they come under.
///
/// A catalogue (the engine's package) holds these; the store fetches them.
final class MediaModel {
  const MediaModel({
    required this.id,
    required this.title,
    required this.purpose,
    required this.baseUrl,
    required this.downloads,
    required this.licence,
    required this.licenceUrl,
    this.attribution,
  });

  /// Reads the JSON form written by [toJson].
  factory MediaModel.fromJson(JsonMap json) => MediaModel(
    id: _required<String>(json, 'id'),
    title: _required<String>(json, 'title'),
    purpose: _required<String>(json, 'purpose'),
    baseUrl: Uri.parse(_required<String>(json, 'baseUrl')),
    downloads: [
      for (final Object? d in _required<List<Object?>>(json, 'downloads'))
        ModelDownload.fromJson((d! as Map<Object?, Object?>).cast()),
    ],
    licence: _required<String>(json, 'licence'),
    licenceUrl: _required<String>(json, 'licenceUrl'),
    attribution: _optional<String>(json, 'attribution'),
  );

  /// Unique in a store; the name of the model's folder there.
  final String id;

  /// The model's name for a person.
  final String title;

  /// What the model is for, in a sentence.
  final String purpose;

  /// Where the catalogue fetches [downloads] from; a store may be given a
  /// base URL of its own (an application's mirror).
  final Uri baseUrl;

  /// What is downloaded: single files, or archives the files are taken out
  /// of.
  final List<ModelDownload> downloads;

  /// The licence the files come under, as an SPDX identifier (`MIT`,
  /// `CC-BY-4.0`).
  final String licence;

  /// Where the licence's text is.
  final String licenceUrl;

  /// The notice the licence asks an application to show, null where it asks
  /// for none beyond the licence.
  final String? attribution;

  /// Every file the engine opens, in the order of [downloads].
  List<ModelFile> get files => [
    for (final ModelDownload d in downloads) ...d.files,
  ];

  /// The bytes downloaded to fetch the model.
  int get downloadSize =>
      downloads.fold(0, (int n, ModelDownload d) => n + d.size);

  /// The bytes the model's files take on disk.
  int get size => files.fold(0, (int n, ModelFile f) => n + f.size);

  /// The file whose path is [path]; a [StateError] when there is none.
  ModelFile file(String path) => files.firstWhere(
    (ModelFile f) => f.path == path,
    orElse: () => throw StateError('$id has no file "$path"'),
  );

  JsonMap toJson() => {
    'id': id,
    'title': title,
    'purpose': purpose,
    'baseUrl': '$baseUrl',
    'downloads': [for (final ModelDownload d in downloads) d.toJson()],
    'licence': licence,
    'licenceUrl': licenceUrl,
    if (attribution != null) 'attribution': attribution,
  };

  @override
  String toString() => 'MediaModel($id)';
}

/// One download of a model: a file kept as it is, or an archive
/// (`.tar.bz2`) some of whose members are kept.
final class ModelDownload {
  /// A file kept as it is, under [name].
  ModelDownload.file(this.name, {required this.size, required this.sha256})
    : files = [ModelFile(name, size: size, sha256: sha256)],
      isArchive = false;

  /// A `.tar.bz2` archive of which [files] are kept; the rest of it is never
  /// written.
  const ModelDownload.archive(
    this.name, {
    required this.size,
    required this.sha256,
    required this.files,
  }) : isArchive = true;

  /// Reads the JSON form written by [toJson].
  factory ModelDownload.fromJson(JsonMap json) {
    final String name = _required<String>(json, 'name');
    final int size = _required<int>(json, 'size');
    final String sha256 = _required<String>(json, 'sha256');
    if (!_required<bool>(json, 'archive')) {
      return ModelDownload.file(name, size: size, sha256: sha256);
    }
    return ModelDownload.archive(
      name,
      size: size,
      sha256: sha256,
      files: [
        for (final Object? f in _required<List<Object?>>(json, 'files'))
          ModelFile.fromJson((f! as Map<Object?, Object?>).cast()),
      ],
    );
  }

  /// The file's name under the base URL.
  final String name;

  /// Its size in bytes.
  final int size;

  /// Its SHA-256, lower-case hex.
  final String sha256;

  /// Whether it is an archive of which [files] are taken.
  final bool isArchive;

  /// The files it gives.
  final List<ModelFile> files;

  JsonMap toJson() => {
    'name': name,
    'size': size,
    'sha256': sha256,
    'archive': isArchive,
    if (isArchive) 'files': [for (final ModelFile f in files) f.toJson()],
  };
}

/// A file an engine opens: where it lies in the model's folder, its size and
/// its SHA-256, and for a file taken out of an archive, its name there.
final class ModelFile {
  const ModelFile(
    this.path, {
    required this.size,
    required this.sha256,
    this.member,
  });

  /// Reads the JSON form written by [toJson].
  factory ModelFile.fromJson(JsonMap json) => ModelFile(
    _required<String>(json, 'path'),
    size: _required<int>(json, 'size'),
    sha256: _required<String>(json, 'sha256'),
    member: _optional<String>(json, 'member'),
  );

  /// Relative to the model's folder, `/`-separated.
  final String path;

  /// Bytes.
  final int size;

  /// Lower-case hex.
  final String sha256;

  /// Its name in the archive it is taken from; null for a file downloaded
  /// as it is.
  final String? member;

  JsonMap toJson() => {
    'path': path,
    'size': size,
    'sha256': sha256,
    if (member != null) 'member': member,
  };
}

/// What an application shows on its licence page for a model it fetched.
final class ModelLicence {
  const ModelLicence({
    required this.id,
    required this.title,
    required this.licence,
    required this.licenceUrl,
    this.attribution,
  });

  /// The licence of [model].
  factory ModelLicence.of(MediaModel model) => ModelLicence(
    id: model.id,
    title: model.title,
    licence: model.licence,
    licenceUrl: model.licenceUrl,
    attribution: model.attribution,
  );

  final String id;
  final String title;

  /// SPDX identifier.
  final String licence;
  final String licenceUrl;

  /// The notice the licence asks for; null where it asks for none.
  final String? attribution;

  /// The notice as one block of text: the title, the attribution where
  /// there is one, the licence and its URL.
  String toText() =>
      [title, ?attribution, 'Licence: $licence ($licenceUrl)'].join('\n');

  @override
  String toString() => 'ModelLicence($id, $licence)';
}

/// How far a fetch is, in bytes.
final class ModelProgress {
  const ModelProgress({
    required this.received,
    required this.total,
    required this.download,
  });

  /// Bytes downloaded so far for the model.
  final int received;

  /// Bytes the model's downloads add up to.
  final int total;

  /// The download under way.
  final String download;

  /// Between 0 and 1.
  double get fraction => total <= 0 ? 0 : (received / total).clamp(0.0, 1.0);

  @override
  String toString() => 'ModelProgress($received of $total, $download)';
}

/// Told as a fetch advances.
typedef ModelProgressCallback = void Function(ModelProgress progress);

T _required<T extends Object>(JsonMap json, String key) {
  final Object? value = json[key];
  if (value is T) return value;
  throw MediaJsonException(
    value == null
        ? 'missing "$key"'
        : '"$key" is ${value.runtimeType}, expected $T',
    json,
  );
}

T? _optional<T extends Object>(JsonMap json, String key) {
  final Object? value = json[key];
  if (value == null || value is T) return value as T?;
  throw MediaJsonException('"$key" is ${value.runtimeType}, expected $T', json);
}
