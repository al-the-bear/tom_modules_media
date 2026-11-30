/// What a platform says about a piece of media.
library;

import 'json.dart';

/// The facts of a media file as far as the platform that opened it knows
/// them: every field but [hasAudio] and [hasVideo] may be null.
///
/// [duration] is what the container states and need not be exact to the
/// sample; code that reads sound to the end reads until the stream ends.
final class MediaInfo {
  const MediaInfo({
    required this.hasAudio,
    required this.hasVideo,
    this.duration,
    this.container,
    this.sizeBytes,
    this.audioCodec,
    this.sampleRate,
    this.channels,
    this.videoCodec,
    this.width,
    this.height,
    this.frameRate,
  });

  /// Reads the JSON form written by [toJson].
  factory MediaInfo.fromJson(JsonMap json) => MediaInfo(
    hasAudio: jsonRequired<bool>(json, 'hasAudio'),
    hasVideo: jsonRequired<bool>(json, 'hasVideo'),
    duration: jsonOptionalDuration(json, 'durationMs'),
    container: jsonOptional<String>(json, 'container'),
    sizeBytes: jsonOptional<int>(json, 'sizeBytes'),
    audioCodec: jsonOptional<String>(json, 'audioCodec'),
    sampleRate: jsonOptional<int>(json, 'sampleRate'),
    channels: jsonOptional<int>(json, 'channels'),
    videoCodec: jsonOptional<String>(json, 'videoCodec'),
    width: jsonOptional<int>(json, 'width'),
    height: jsonOptional<int>(json, 'height'),
    frameRate: jsonOptional<double>(json, 'frameRate'),
  );

  final bool hasAudio;
  final bool hasVideo;

  /// The length the container states.
  final Duration? duration;

  /// The container by its usual name (`mp4`, `webm`).
  final String? container;

  final int? sizeBytes;

  /// The audio codec by the platform's name for it (`aac`, `opus`).
  final String? audioCodec;

  /// Sample frames a second of the audio track.
  final int? sampleRate;

  /// Channels of the audio track.
  final int? channels;

  /// The video codec by the platform's name for it (`h264`, `hevc`, `vp9`).
  final String? videoCodec;

  /// Width of the picture in pixels, as shown (rotation applied).
  final int? width;

  /// Height of the picture in pixels, as shown (rotation applied).
  final int? height;

  /// Frames a second.
  final double? frameRate;

  JsonMap toJson() => {
    'hasAudio': hasAudio,
    'hasVideo': hasVideo,
    if (duration != null) 'durationMs': durationToJson(duration!),
    if (container != null) 'container': container,
    if (sizeBytes != null) 'sizeBytes': sizeBytes,
    if (audioCodec != null) 'audioCodec': audioCodec,
    if (sampleRate != null) 'sampleRate': sampleRate,
    if (channels != null) 'channels': channels,
    if (videoCodec != null) 'videoCodec': videoCodec,
    if (width != null) 'width': width,
    if (height != null) 'height': height,
    if (frameRate != null) 'frameRate': frameRate,
  };

  List<Object?> get _fields => [
    hasAudio,
    hasVideo,
    duration,
    container,
    sizeBytes,
    audioCodec,
    sampleRate,
    channels,
    videoCodec,
    width,
    height,
    frameRate,
  ];

  @override
  bool operator ==(Object other) =>
      other is MediaInfo && listEquals(other._fields, _fields);

  @override
  int get hashCode => Object.hashAll(_fields);

  @override
  String toString() => 'MediaInfo(${toJson()})';
}
