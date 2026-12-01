/// The extractor over each platform's own decoders.
library;

import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart' show PlatformException;
import 'package:tom_media_extract/tom_media_extract.dart';

import 'backend.dart';
import 'converter.dart';

/// Sound and still frames out of media files with the platform's own
/// demuxers and decoders: AVFoundation on macOS and iOS, `MediaExtractor`
/// and `MediaCodec` on Android, Media Foundation on Windows, the system's
/// GStreamer on Linux, Web Audio, WebCodecs and a `<video>` element in the
/// browser.
///
/// - **Sound** comes as chunks in the format asked for, exact to the sample:
///   the platform decodes from a little before the start, and this class
///   places every decoded block by its position, mixes the channels by one
///   rule everywhere and resamples with a windowed-sinc filter where the
///   platform does not. A long file is read in pieces, with progress and
///   cancellation.
/// - **Frames** come exact or from the nearest key frame, as asked, with the
///   file kept open from one frame to the next.
/// - **What the platform cannot read** fails with [MediaUnsupported] and the
///   platform's own reason (WebM and MKV on Apple's platforms, a missing
///   GStreamer plug-in, HEVC on a Windows without its decoder).
final class PlatformMediaExtractor implements MediaExtractor {
  PlatformMediaExtractor({ExtractBackend? backend, this.blockFrames})
    : _backend = backend ?? defaultBackend;

  /// The backend every new extractor takes unless it is given one: the
  /// native plugin's, replaced by the browser's when the plugin registers
  /// for the web.
  static ExtractBackend defaultBackend = ChannelExtractBackend();

  final ExtractBackend _backend;

  /// Frames asked of the platform per block; a second of the source's rate
  /// when null.
  final int? blockFrames;

  /// How far before the start the platform decodes: a decoder drops its
  /// first output after a seek, and starts on a packet, not a sample.
  static const Duration preroll = Duration(milliseconds: 200);

  bool _disposed = false;

  void _check(TomCancellationToken cancel, String operation) {
    if (cancel.isCancelled) {
      throw TomOperationCancelled(operation, cancel.reason);
    }
    if (_disposed) {
      throw const MediaFailed('The extractor has been disposed.');
    }
  }

  /// Runs a platform call and turns its failure into a typed error.
  Future<T> _platform<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on PlatformException catch (error) {
      throw mapPlatformError(error);
    }
  }

  @override
  Future<ExtractorCapabilities> capabilities({
    TomCancellationToken cancel = TomCancellationToken.none,
  }) async {
    _check(cancel, 'capabilities');
    final BackendCapabilities answer = await _platform(_backend.capabilities);
    final String? unavailable = answer.unavailable;
    if (unavailable != null) {
      return ExtractorCapabilities.unavailable(
        unavailable,
        requirements: answer.requirements,
      );
    }
    return ExtractorCapabilities.available(
      streamsLongMedia: answer.streamsLongMedia,
      requirements: answer.requirements,
    );
  }

  @override
  Future<MediaInfo> info(
    MediaSource source, {
    TomCancellationToken cancel = TomCancellationToken.none,
  }) async {
    _check(cancel, 'info');
    final String location = await _platform(() => _backend.locate(source));
    _check(cancel, 'info');
    return mediaInfoOf(await _platform(() => _backend.info(location)));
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
    _check(cancel, 'audio');
    final String location = await _platform(() => _backend.locate(source));
    Duration? total = duration;
    if (total == null && onProgress != null) {
      final Duration? whole = (await info(source, cancel: cancel)).duration;
      if (whole != null && whole > start) total = whole - start;
    }
    final Duration from = start > preroll ? start - preroll : Duration.zero;
    final AudioOpened opened = await _platform(
      () => _backend.audioOpen(
        location,
        start: from,
        sampleRate: format.sampleRate,
      ),
    );
    final int first = format.framesIn(start);
    final int? asked = duration == null
        ? null
        : first + format.framesIn(duration);
    // Where the file says the sound ends: the codec's padding after it is
    // not sound.
    final int? stated = opened.end == null
        ? null
        : (opened.end! * format.sampleRate / opened.sampleRate).round();
    final int? end = asked == null
        ? stated
        : stated == null
        ? asked
        : math.min(asked, stated);
    final PcmConverter converter = PcmConverter(
      sourceRate: opened.sampleRate,
      sourceChannels: opened.channels,
      target: format,
      firstFrame: first,
      granule: opened.granule,
      leadIn: opened.leadIn,
    );
    final int perRead = blockFrames ?? opened.sampleRate;
    final _Chunker chunker = _Chunker(format, end);
    try {
      while (true) {
        _check(cancel, 'audio');
        final AudioBlock? block = await _platform(
          () => _backend.audioRead(opened.handle, frames: perRead),
        );
        final ConvertedBlock? converted = block == null
            ? converter.finish()
            : converter.add(block.position, block.samples);
        final bool last =
            block == null || (end != null && converter.nextFrame >= end);
        final AudioChunk? chunk = chunker.take(converted, last: last);
        if (chunk != null) {
          yield chunk;
          onProgress?.call(
            MediaProgress(done: chunk.end - start, total: total),
          );
        }
        if (last) break;
      }
    } finally {
      await _backend.audioClose(opened.handle);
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
    _check(cancel, 'audioToWav');
    final Stream<AudioChunk> sound = audio(
      source,
      format: format,
      onProgress: onProgress,
      cancel: cancel,
    );
    if (!_backend.hasFiles) {
      // A browser has no files: the WAV comes back as bytes.
      final BytesBuilder data = BytesBuilder(copy: false);
      await for (final AudioChunk chunk in sound) {
        data.add(chunk.toInt16Bytes());
      }
      final Uint8List pcm = data.takeBytes();
      return MediaSource.bytes(
        Uint8List.fromList([...wavHeader(format, pcm.length), ...pcm]),
        name: 'audio.wav',
        mimeType: 'audio/wav',
      );
    }
    if (path == null) throw ArgumentError.notNull('path');
    final int handle = await _platform(() => _backend.wavOpen(path));
    try {
      await for (final AudioChunk chunk in sound) {
        await _platform(() => _backend.wavWrite(handle, chunk.toInt16Bytes()));
      }
    } finally {
      await _backend.wavClose(handle, format);
    }
    return MediaSource.file(path);
  }

  @override
  Future<MediaFrame> frame(
    MediaSource source, {
    required Duration at,
    bool exact = true,
    int? maxWidth,
    MediaImageFormat format = MediaImageFormat.jpeg,
    TomCancellationToken cancel = TomCancellationToken.none,
  }) => frames(
    source,
    times: [at],
    exact: exact,
    maxWidth: maxWidth,
    format: format,
    cancel: cancel,
  ).single;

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
    _check(cancel, 'frames');
    if (times.isEmpty) return;
    final String location = await _platform(() => _backend.locate(source));
    final int handle = await _platform(() => _backend.framesOpen(location));
    try {
      for (int i = 0; i < times.length; i++) {
        _check(cancel, 'frames');
        final FrameRead read = await _platform(
          () => _backend.frameAt(
            handle,
            time: times[i],
            exact: exact,
            maxWidth: maxWidth,
            format: format,
          ),
        );
        yield MediaFrame(
          time: read.time ?? times[i],
          width: read.width,
          height: read.height,
          bytes: read.bytes,
          format: format,
          exact: exact,
        );
        onProgress?.call(
          MediaProgress(
            done: Duration(milliseconds: i + 1),
            total: Duration(milliseconds: times.length),
            note: 'frame ${i + 1} of ${times.length}',
          ),
        );
      }
    } finally {
      await _backend.framesClose(handle);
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
    final Duration? duration = (await info(source, cancel: cancel)).duration;
    if (duration == null || duration <= Duration.zero) {
      throw const MediaUnsupported(
        'The video states no duration to spread thumbnails over.',
      );
    }
    return frames(
      source,
      times: thumbnailTimes(duration, count),
      exact: false,
      maxWidth: width,
      onProgress: onProgress,
      cancel: cancel,
    ).toList();
  }

  @override
  Future<void> dispose() async => _disposed = true;
}

/// The typed error for what the platform threw: `unsupported` (the platform
/// cannot read the file or codec, with its reason), `tooLong` (a browser
/// without a way to read the file in pieces), anything else a failure.
MediaException mapPlatformError(PlatformException error) {
  final String? reason = error.message;
  return switch (error.code) {
    'unsupported' => MediaUnsupported(
      'This platform cannot read this file.',
      detail: reason,
    ),
    'tooLong' => MediaUnsupported(
      'The file is too long for this browser.',
      detail: reason,
    ),
    'notFound' => MediaFailed('The file is not there.', detail: reason),
    _ => MediaFailed('The platform could not read the file.', detail: reason),
  };
}

/// [answer] of a platform's `info` as [MediaInfo].
MediaInfo mediaInfoOf(Map<String, Object?> answer) {
  final Object? durationUs = answer['durationUs'];
  final Object? frameRate = answer['frameRate'];
  return MediaInfo(
    hasAudio: answer['hasAudio'] as bool? ?? false,
    hasVideo: answer['hasVideo'] as bool? ?? false,
    duration: durationUs == null
        ? null
        : Duration(microseconds: (durationUs as num).round()),
    container: answer['container'] as String?,
    sizeBytes: answer['sizeBytes'] as int?,
    audioCodec: answer['audioCodec'] as String?,
    sampleRate: answer['sampleRate'] as int?,
    channels: answer['channels'] as int?,
    videoCodec: answer['videoCodec'] as String?,
    width: answer['width'] as int?,
    height: answer['height'] as int?,
    frameRate: frameRate == null ? null : (frameRate as num).toDouble(),
  );
}

/// The 44 bytes that open a 16-bit PCM WAV file of [dataBytes] bytes.
Uint8List wavHeader(PcmFormat format, int dataBytes) {
  final ByteData header = ByteData(44);
  void tag(int at, String text) {
    for (int i = 0; i < 4; i++) {
      header.setUint8(at + i, text.codeUnitAt(i));
    }
  }

  final int blockAlign = format.channels * 2;
  tag(0, 'RIFF');
  header.setUint32(4, 36 + dataBytes, Endian.little);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  header.setUint32(16, 16, Endian.little);
  header.setUint16(20, 1, Endian.little);
  header.setUint16(22, format.channels, Endian.little);
  header.setUint32(24, format.sampleRate, Endian.little);
  header.setUint32(28, format.sampleRate * blockAlign, Endian.little);
  header.setUint16(32, blockAlign, Endian.little);
  header.setUint16(34, 16, Endian.little);
  tag(36, 'data');
  header.setUint32(40, dataBytes, Endian.little);
  return header.buffer.asUint8List();
}

/// Gathers converted blocks into chunks whose length is a whole number of
/// microseconds, so that each chunk starts exactly where the one before
/// ended; the rest waits for the next block. Nothing at or after [end] (an
/// output frame index) is given.
final class _Chunker {
  _Chunker(this.format, this.end)
    : _unit = format.sampleRate ~/ _gcd(format.sampleRate, 1000000);

  final PcmFormat format;
  final int? end;

  /// The fewest frames that last a whole number of microseconds.
  final int _unit;

  final List<double> _pending = [];
  int? _first;

  static int _gcd(int a, int b) => b == 0 ? a : _gcd(b, a % b);

  AudioChunk? take(ConvertedBlock? block, {required bool last}) {
    final int channels = format.channels;
    if (block != null && block.samples.isNotEmpty) {
      _first ??= block.first;
      _pending.addAll(block.samples);
    }
    final int? first = _first;
    if (first == null) return null;
    int frames = _pending.length ~/ channels;
    final int? stop = end;
    if (stop != null && first + frames > stop) frames = stop - first;
    if (!last) frames -= frames % _unit;
    if (frames <= 0) return null;
    final Float32List samples = Float32List.fromList(
      _pending.sublist(0, frames * channels),
    );
    _pending.removeRange(0, frames * channels);
    _first = first + frames;
    return AudioChunk(
      format: format,
      samples: samples,
      start: format.durationOf(first),
    );
  }
}
