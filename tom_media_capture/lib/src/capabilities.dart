/// What a recorder can do here.
library;

import 'package:tom_media_model/tom_media_model.dart';

/// What an audio recorder offers on this platform, in this installation.
///
/// [formats] holds the formats that were seen to start, not those the
/// platform claims: a platform may say it encodes a format and then fail.
final class AudioRecorderCapabilities extends MediaCapability {
  const AudioRecorderCapabilities.available({
    required this.formats,
    this.pause = true,
    this.sampleStream = true,
    this.requirements = const [],
  }) : super.available();

  const AudioRecorderCapabilities.unavailable(
    super.reason, {
    super.code,
    this.requirements = const [],
  }) : formats = const [],
       pause = false,
       sampleStream = false,
       super.unavailable();

  /// The file formats that can be recorded.
  final List<AudioFileFormat> formats;

  /// Whether a recording can be paused and resumed.
  final bool pause;

  /// Whether the raw samples can be had while recording.
  final bool sampleStream;

  /// What has to be installed for more than is offered now, in words
  /// ("ffmpeg, for AAC, Opus and FLAC").
  final List<String> requirements;

  @override
  JsonMap toJson() => {
    ...super.toJson(),
    'formats': [for (final f in formats) f.name],
    'pause': pause,
    'sampleStream': sampleStream,
    if (requirements.isNotEmpty) 'requirements': requirements,
  };
}

/// What a video recorder offers on this platform, in this installation.
final class VideoRecorderCapabilities extends MediaCapability {
  const VideoRecorderCapabilities.available({
    required this.mimeType,
    this.pause = true,
    this.requirements = const [],
  }) : super.available();

  const VideoRecorderCapabilities.unavailable(
    super.reason, {
    super.code,
    this.requirements = const [],
  }) : mimeType = null,
       pause = false,
       super.unavailable();

  /// The media type recordings come in (`video/mp4`; `video/webm` in a
  /// browser).
  final String? mimeType;

  /// Whether a recording can be paused and resumed.
  final bool pause;

  /// What has to be installed for this to work, in words.
  final List<String> requirements;

  @override
  JsonMap toJson() => {
    ...super.toJson(),
    if (mimeType != null) 'mimeType': mimeType,
    'pause': pause,
    if (requirements.isNotEmpty) 'requirements': requirements,
  };
}
