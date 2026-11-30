/// An extractor that decodes nothing: a test scripts what it answers.
library;

import 'dart:typed_data';

import 'package:tom_media_model/tom_media_model.dart';

import 'extractor.dart';

void _check(TomCancellationToken cancel, String operation) {
  if (cancel.isCancelled) {
    throw TomOperationCancelled(operation, cancel.reason);
  }
}

/// An extractor for tests. Every source has the facts in [info] and a sound
/// of [mediaInfo]'s duration, silent unless [sample] says otherwise; a frame
/// is a tiny picture that carries the time it was asked for. A source in
/// [unsupported] fails as an unreadable file does.
class FakeMediaExtractor implements MediaExtractor {
  FakeMediaExtractor({
    this.capability = const ExtractorCapabilities.available(),
    this.mediaInfo = const MediaInfo(
      hasAudio: true,
      hasVideo: true,
      duration: Duration(seconds: 10),
      container: 'mp4',
      audioCodec: 'aac',
      sampleRate: 44100,
      channels: 2,
      videoCodec: 'h264',
      width: 320,
      height: 240,
      frameRate: 30,
    ),
    this.chunk = const Duration(seconds: 1),
    this.sample,
  });

  /// What [capabilities] answers.
  ExtractorCapabilities capability;

  /// What [info] answers for every source.
  MediaInfo mediaInfo;

  /// The length of the chunks [audio] yields.
  Duration chunk;

  /// The value of the sample of frame [frame] and channel [channel];
  /// silence when null.
  double Function(int frame, int channel)? sample;

  /// Sources that fail with [MediaUnsupported], with the platform's reason.
  final Map<MediaSource, String> unsupported = {};

  /// The calls made, in order, as `name(source label)`.
  final List<String> calls = [];

  bool disposed = false;

  void _begin(String call, MediaSource source, TomCancellationToken cancel) {
    _check(cancel, call);
    calls.add('$call(${source.label})');
    capability.ensure();
    final String? reason = unsupported[source];
    if (reason != null) {
      throw MediaUnsupported(
        'This platform cannot read this file.',
        detail: reason,
      );
    }
  }

  @override
  Future<ExtractorCapabilities> capabilities({
    TomCancellationToken cancel = TomCancellationToken.none,
  }) async {
    _check(cancel, 'capabilities');
    return capability;
  }

  @override
  Future<MediaInfo> info(
    MediaSource source, {
    TomCancellationToken cancel = TomCancellationToken.none,
  }) async {
    _begin('info', source, cancel);
    return mediaInfo;
  }

  @override
  Stream<AudioChunk> audio(
    MediaSource source, {
    PcmFormat format = PcmFormat.speech,
    Duration start = Duration.zero,
    Duration? duration,
    MediaProgressCallback? onProgress,
    TomCancellationToken cancel = TomCancellationToken.none,
  }) async* {
    _begin('audio', source, cancel);
    final Duration whole = mediaInfo.duration ?? Duration.zero;
    final int first = format.framesIn(start);
    int last = format.framesIn(whole);
    if (duration != null) {
      final int wanted = first + format.framesIn(duration);
      last = wanted < last ? wanted : last;
    }
    final int step = format.framesIn(chunk);
    for (int at = first; at < last; at += step) {
      _check(cancel, 'audio');
      final int frames = at + step > last ? last - at : step;
      final Float32List samples = Float32List(frames * format.channels);
      final double Function(int, int)? value = sample;
      if (value != null) {
        for (int f = 0; f < frames; f++) {
          for (int c = 0; c < format.channels; c++) {
            samples[f * format.channels + c] = value(at + f, c);
          }
        }
      }
      final AudioChunk piece = AudioChunk(
        format: format,
        samples: samples,
        start: format.durationOf(at),
      );
      onProgress?.call(MediaProgress(done: piece.end, total: whole));
      yield piece;
    }
  }

  @override
  Future<MediaSource> audioToWav(
    MediaSource source, {
    String? path,
    PcmFormat format = PcmFormat.speech,
    MediaProgressCallback? onProgress,
    TomCancellationToken cancel = TomCancellationToken.none,
  }) async {
    _begin('audioToWav', source, cancel);
    return path == null
        ? MediaSource.bytes(
            Uint8List(44),
            name: 'audio.wav',
            mimeType: 'audio/wav',
          )
        : MediaSource.file(path);
  }

  MediaFrame _frame(
    Duration at,
    bool exact,
    int? maxWidth,
    MediaImageFormat f,
  ) {
    final int fullWidth = mediaInfo.width ?? 320;
    final int fullHeight = mediaInfo.height ?? 240;
    final int width = maxWidth == null || maxWidth >= fullWidth
        ? fullWidth
        : maxWidth;
    return MediaFrame(
      time: at,
      width: width,
      height: (fullHeight * width / fullWidth).round(),
      // The time asked for, so a test can tell the frames apart.
      bytes: Uint8List(8)..buffer.asByteData().setInt64(0, at.inMicroseconds),
      format: f,
      exact: exact,
    );
  }

  @override
  Future<MediaFrame> frame(
    MediaSource source, {
    required Duration at,
    bool exact = true,
    int? maxWidth,
    MediaImageFormat format = MediaImageFormat.jpeg,
    TomCancellationToken cancel = TomCancellationToken.none,
  }) async {
    _begin('frame', source, cancel);
    if (!mediaInfo.hasVideo) {
      throw const MediaUnsupported('This file has no picture.');
    }
    return _frame(at, exact, maxWidth, format);
  }

  @override
  Stream<MediaFrame> frames(
    MediaSource source, {
    required List<Duration> times,
    bool exact = true,
    int? maxWidth,
    MediaImageFormat format = MediaImageFormat.jpeg,
    MediaProgressCallback? onProgress,
    TomCancellationToken cancel = TomCancellationToken.none,
  }) async* {
    _begin('frames', source, cancel);
    if (!mediaInfo.hasVideo) {
      throw const MediaUnsupported('This file has no picture.');
    }
    for (final Duration at in times) {
      _check(cancel, 'frames');
      onProgress?.call(MediaProgress(done: at, total: mediaInfo.duration));
      yield _frame(at, exact, maxWidth, format);
    }
  }

  @override
  Future<List<MediaFrame>> thumbnails(
    MediaSource source, {
    required int count,
    int width = 160,
    MediaProgressCallback? onProgress,
    TomCancellationToken cancel = TomCancellationToken.none,
  }) async {
    _begin('thumbnails', source, cancel);
    if (!mediaInfo.hasVideo) {
      throw const MediaUnsupported('This file has no picture.');
    }
    return [
      for (final Duration at in thumbnailTimes(
        mediaInfo.duration ?? Duration.zero,
        count,
      ))
        _frame(at, false, width, MediaImageFormat.jpeg),
    ];
  }

  @override
  Future<void> dispose() async {
    disposed = true;
  }
}
