/// Where media comes from.
library;

import 'dart:typed_data';

import 'json.dart';

/// A piece of media an operation reads: a file by its path, bytes in memory,
/// or a URL (in the browser a recording is a blob URL).
///
/// Sealed: an implementation switches over the three and says which it
/// cannot take.
sealed class MediaSource {
  const MediaSource();

  /// A file by its path.
  const factory MediaSource.file(String path) = MediaFileSource;

  /// Bytes in memory.
  const factory MediaSource.bytes(
    Uint8List bytes, {
    String? name,
    String? mimeType,
  }) = MediaBytesSource;

  /// A URL: `https:`, or in the browser `blob:`.
  const factory MediaSource.url(Uri uri, {String? mimeType}) = MediaUrlSource;

  /// Reads the JSON form written by [toJson].
  factory MediaSource.fromJson(JsonMap json) =>
      switch (jsonRequired<String>(json, 'kind')) {
        'file' => MediaFileSource(jsonRequired<String>(json, 'path')),
        'bytes' => MediaBytesSource(
          jsonBytes(json, 'bytes'),
          name: jsonOptional<String>(json, 'name'),
          mimeType: jsonOptional<String>(json, 'mimeType'),
        ),
        'url' => MediaUrlSource(
          Uri.parse(jsonRequired<String>(json, 'url')),
          mimeType: jsonOptional<String>(json, 'mimeType'),
        ),
        final String other => throw MediaJsonException(
          '"kind" is "$other", not file, bytes or url',
          json,
        ),
      };

  /// A name to show: the file's name, the bytes' name, the URL's last
  /// segment.
  String get label;

  JsonMap toJson();
}

/// A file by its path.
final class MediaFileSource extends MediaSource {
  const MediaFileSource(this.path);

  final String path;

  @override
  String get label => path.split(RegExp(r'[/\\]')).last;

  @override
  JsonMap toJson() => {'kind': 'file', 'path': path};

  @override
  bool operator ==(Object other) =>
      other is MediaFileSource && other.path == path;

  @override
  int get hashCode => path.hashCode;

  @override
  String toString() => 'MediaSource.file($path)';
}

/// Bytes in memory, with the name and type they came with where known.
final class MediaBytesSource extends MediaSource {
  const MediaBytesSource(this.bytes, {this.name, this.mimeType});

  final Uint8List bytes;

  /// A file name, where the bytes came with one: it tells the container.
  final String? name;

  /// The media type, where known (`video/webm`).
  final String? mimeType;

  @override
  String get label => name ?? '${bytes.length} bytes';

  @override
  JsonMap toJson() => {
    'kind': 'bytes',
    'bytes': bytesToJson(bytes),
    if (name != null) 'name': name,
    if (mimeType != null) 'mimeType': mimeType,
  };

  @override
  bool operator ==(Object other) =>
      other is MediaBytesSource &&
      other.name == name &&
      other.mimeType == mimeType &&
      listEquals(other.bytes, bytes);

  @override
  int get hashCode => Object.hash(name, mimeType, Object.hashAll(bytes));

  @override
  String toString() => 'MediaSource.bytes($label)';
}

/// A URL.
final class MediaUrlSource extends MediaSource {
  const MediaUrlSource(this.uri, {this.mimeType});

  final Uri uri;

  /// The media type, where known: a blob URL has no file name to tell it.
  final String? mimeType;

  @override
  String get label =>
      uri.pathSegments.isEmpty ? uri.toString() : uri.pathSegments.last;

  @override
  JsonMap toJson() => {
    'kind': 'url',
    'url': uri.toString(),
    if (mimeType != null) 'mimeType': mimeType,
  };

  @override
  bool operator ==(Object other) =>
      other is MediaUrlSource && other.uri == uri && other.mimeType == mimeType;

  @override
  int get hashCode => Object.hash(uri, mimeType);

  @override
  String toString() => 'MediaSource.url($uri)';
}
