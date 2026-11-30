/// The extractor: sound and still frames out of a media file.
library;

import 'package:tom_media_model/tom_media_model.dart';

/// What an extractor offers on this platform, in this installation.
final class ExtractorCapabilities extends MediaCapability {
  const ExtractorCapabilities.available({
    this.audio = true,
    this.frames = true,
    this.streamsLongMedia = true,
    this.requirements = const [],
  }) : super.available();

  const ExtractorCapabilities.unavailable(
    super.reason, {
    super.code,
    this.requirements = const [],
  }) : audio = false,
       frames = false,
       streamsLongMedia = false,
       super.unavailable();

  /// Whether sound can be extracted.
  final bool audio;

  /// Whether still frames can be extracted.
  final bool frames;

  /// Whether a long file is read in pieces. Where it is not, the whole track
  /// is decoded into memory and a long file is refused.
  final bool streamsLongMedia;

  /// What has to be installed for files that do not open now, in words (the
  /// GStreamer plug-in packages on Linux).
  final List<String> requirements;

  @override
  JsonMap toJson() => {
    ...super.toJson(),
    'audio': audio,
    'frames': frames,
    'streamsLongMedia': streamsLongMedia,
    if (requirements.isNotEmpty) 'requirements': requirements,
  };
}

/// Reads media files: their facts, their sound, their frames.
///
/// A file or codec the platform cannot read fails with [MediaUnsupported]
/// carrying the platform's own reason, never with silence or an empty
/// result.
abstract interface class MediaExtractor {
  /// What can be extracted here; asked before anything is started.
  Future<ExtractorCapabilities> capabilities({
    TomCancellationToken cancel = TomCancellationToken.none,
  });

  /// What the platform says about [source].
  Future<MediaInfo> info(
    MediaSource source, {
    TomCancellationToken cancel = TomCancellationToken.none,
  });

  /// The sound of [source] in [format], as chunks that follow each other
  /// without gap or overlap, from [start] for [duration] (to the end when
  /// null), exact to the sample. The stream ends where the sound ends,
  /// which need not be where [MediaInfo.duration] says. Cancelling the
  /// subscription or [cancel] stops the decoding.
  Stream<AudioChunk> audio(
    MediaSource source, {
    PcmFormat format = PcmFormat.speech,
    Duration start = Duration.zero,
    Duration? duration,
    MediaProgressCallback? onProgress,
    TomCancellationToken cancel = TomCancellationToken.none,
  });

  /// The sound of [source] written as a 16-bit WAV file in [format]: at
  /// [path] where the platform has files, else (a browser) as bytes.
  Future<MediaSource> audioToWav(
    MediaSource source, {
    String? path,
    PcmFormat format = PcmFormat.speech,
    MediaProgressCallback? onProgress,
    TomCancellationToken cancel = TomCancellationToken.none,
  });

  /// One frame of the video at [at]: the frame shown at that time when
  /// [exact], else the nearest key frame, which is faster. [maxWidth] scales
  /// the picture down while decoding; null keeps its size.
  Future<MediaFrame> frame(
    MediaSource source, {
    required Duration at,
    bool exact = true,
    int? maxWidth,
    MediaImageFormat format = MediaImageFormat.jpeg,
    TomCancellationToken cancel = TomCancellationToken.none,
  });

  /// The frames at [times], in order, with the file kept open between them.
  Stream<MediaFrame> frames(
    MediaSource source, {
    required List<Duration> times,
    bool exact = true,
    int? maxWidth,
    MediaImageFormat format = MediaImageFormat.jpeg,
    MediaProgressCallback? onProgress,
    TomCancellationToken cancel = TomCancellationToken.none,
  });

  /// [count] small pictures spread evenly over the video, from key frames,
  /// [width] pixels wide: a strip to scrub along.
  Future<List<MediaFrame>> thumbnails(
    MediaSource source, {
    required int count,
    int width = 160,
    MediaProgressCallback? onProgress,
    TomCancellationToken cancel = TomCancellationToken.none,
  });

  /// Releases what the extractor holds.
  Future<void> dispose();
}

/// The times of [count] frames spread evenly over [duration]: the middle of
/// each of [count] equal parts, so that neither the first nor the last
/// picture is the black of a fade.
List<Duration> thumbnailTimes(Duration duration, int count) => [
  for (int i = 0; i < count; i++)
    Duration(
      microseconds: (duration.inMicroseconds * (2 * i + 1) / (2 * count))
          .round(),
    ),
];

/// The times from [start] every [interval] up to, not including, [end].
List<Duration> intervalTimes(
  Duration interval, {
  required Duration end,
  Duration start = Duration.zero,
}) {
  if (interval <= Duration.zero) {
    throw ArgumentError.value(interval, 'interval', 'must be positive');
  }
  return [for (Duration t = start; t < end; t += interval) t];
}
