/// A still frame out of a video.
library;

import 'dart:typed_data';

import 'json.dart';

/// How the bytes of a [MediaFrame] are encoded.
enum MediaImageFormat {
  jpeg('image/jpeg'),
  png('image/png'),

  /// Uncompressed, four bytes a pixel (red, green, blue, alpha), row by row.
  rgba('image/x-rgba');

  const MediaImageFormat(this.mimeType);

  final String mimeType;
}

/// One picture of a video: the time of the frame returned, its size and its
/// bytes.
final class MediaFrame {
  const MediaFrame({
    required this.time,
    required this.width,
    required this.height,
    required this.bytes,
    this.format = MediaImageFormat.jpeg,
    this.exact = true,
  });

  /// Reads the JSON form written by [toJson].
  factory MediaFrame.fromJson(JsonMap json) => MediaFrame(
    time: jsonDuration(json, 'timeMs'),
    width: jsonRequired<int>(json, 'width'),
    height: jsonRequired<int>(json, 'height'),
    format: enumFromJson(MediaImageFormat.values, json, 'format'),
    exact: jsonRequired<bool>(json, 'exact'),
    bytes: jsonBytes(json, 'bytes'),
  );

  /// The time of this frame in the video: the frame shown at the time asked
  /// for when [exact], otherwise the key frame the platform chose.
  final Duration time;

  /// Width in pixels, after any scaling and rotation.
  final int width;

  /// Height in pixels, after any scaling and rotation.
  final int height;

  final Uint8List bytes;

  final MediaImageFormat format;

  /// Whether this is the frame shown at the time asked for, and not the
  /// nearest key frame.
  final bool exact;

  JsonMap toJson() => {
    'timeMs': durationToJson(time),
    'width': width,
    'height': height,
    'format': format.name,
    'exact': exact,
    'bytes': bytesToJson(bytes),
  };

  @override
  bool operator ==(Object other) =>
      other is MediaFrame &&
      other.time == time &&
      other.width == width &&
      other.height == height &&
      other.format == format &&
      other.exact == exact &&
      listEquals(other.bytes, bytes);

  @override
  int get hashCode => Object.hash(time, width, height, format, bytes.length);

  @override
  String toString() =>
      'MediaFrame($width×$height at $time, ${format.name}, '
      '${bytes.length} bytes)';
}
