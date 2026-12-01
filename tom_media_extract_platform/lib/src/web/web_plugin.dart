/// The browser's half, registered by Flutter's plugin registration: Web
/// Audio and WebCodecs for the sound, a `<video>` element for the frames.
library;

import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_web_plugins/flutter_web_plugins.dart';
import 'package:tom_media_model/tom_media_model.dart';
import 'package:web/web.dart' as web;

import '../backend.dart';
import '../demux/demuxer.dart';
import '../extractor.dart';
import 'webcodecs.dart';

/// Registers the browser's backend as every new extractor's default.
class TomMediaExtractPlatformWeb {
  static void registerWith(Registrar registrar) {
    PlatformMediaExtractor.defaultBackend = WebExtractBackend();
  }
}

/// The browser's [ExtractBackend].
///
/// - **Sound** of a long file is read in pieces: a demuxer of this package
///   (MP4 and MOV, WebM and Matroska) reads the encoded packets out of the
///   file's Blob slice by slice, and WebCodecs' `AudioDecoder` decodes them.
///   Where the browser has no WebCodecs, the container no demuxer or the
///   codec no decoder, a file up to [wholeDecodeLimit] long is decoded whole
///   by Web Audio's `decodeAudioData`; a longer one is refused as too long
///   for this browser.
/// - **Frames** come from a `<video>` element over the file's Blob, drawn to
///   a canvas once the frame is presented. A browser has no key-frame seek:
///   every frame is the one shown at the time.
final class WebExtractBackend implements ExtractBackend {
  WebExtractBackend({this.wholeDecodeLimit = const Duration(minutes: 10)});

  /// The longest file decoded whole when it cannot be read in pieces.
  final Duration wholeDecodeLimit;

  int _next = 1;
  final Map<int, _AudioSession> _audio = {};
  final Map<int, web.HTMLVideoElement> _videos = {};
  final Map<String, web.Blob> _blobs = {};

  @override
  bool get hasFiles => false;

  @override
  Future<BackendCapabilities> capabilities() async => (
    requirements: const <String>[],
    streamsLongMedia: hasAudioDecoder,
    unavailable: null,
  );

  @override
  Future<String> locate(MediaSource source) async => switch (source) {
    MediaFileSource(:final String path) => path,
    MediaUrlSource(:final Uri uri) => '$uri',
    MediaBytesSource(:final Uint8List bytes, :final String? mimeType) => () {
      final web.Blob blob = web.Blob(
        [bytes.toJS].toJS,
        web.BlobPropertyBag(type: mimeType ?? ''),
      );
      final String url = web.URL.createObjectURL(blob);
      _blobs[url] = blob;
      return url;
    }(),
  };

  Future<web.Blob> _blob(String location) async {
    final web.Blob? known = _blobs[location];
    if (known != null) return known;
    final web.Response response;
    try {
      response = await web.window.fetch(location.toJS).toDart;
    } on Object catch (error) {
      throw PlatformException(code: 'notFound', message: '$location: $error');
    }
    if (!response.ok) {
      throw PlatformException(
        code: 'notFound',
        message: '$location: ${response.status} ${response.statusText}',
      );
    }
    final web.Blob blob = await response.blob().toDart;
    _blobs[location] = blob;
    return blob;
  }

  Future<AudioDemuxer?> _demuxer(web.Blob blob) async {
    try {
      return await openAudioDemuxer(_BlobReader(blob));
    } on MediaException {
      return null;
    }
  }

  @override
  Future<Map<String, Object?>> info(String location) async {
    final web.Blob blob = await _blob(location);
    final AudioDemuxer? demuxer = await _demuxer(blob);
    final Map<String, Object?> out = {
      'sizeBytes': blob.size,
      'hasAudio': demuxer != null,
      'hasVideo': false,
    };
    if (demuxer != null) {
      out['container'] = demuxer.container;
      out['audioCodec'] = demuxer.track.codec;
      out['sampleRate'] = demuxer.track.sampleRate;
      out['channels'] = demuxer.track.channels;
      final Duration? duration = demuxer.duration;
      if (duration != null) out['durationUs'] = duration.inMicroseconds;
    }
    try {
      final web.HTMLVideoElement video = await _open(location);
      final double seconds = video.duration;
      if (seconds.isFinite) {
        out['durationUs'] ??= (seconds * 1000000).round();
      }
      out['hasVideo'] = video.videoWidth > 0;
      if (video.videoWidth > 0) {
        out['width'] = video.videoWidth;
        out['height'] = video.videoHeight;
      }
      // A file the element plays has sound when the demuxer found none
      // only if the browser says so; it does not say, so it stays as found.
    } on PlatformException {
      if (demuxer == null) rethrow;
    }
    return out;
  }

  @override
  Future<AudioOpened> audioOpen(
    String location, {
    required Duration start,
    required int sampleRate,
  }) async {
    final web.Blob blob = await _blob(location);
    final AudioDemuxer? demuxer = await _demuxer(blob);
    final int handle = _next++;
    if (demuxer != null && hasAudioDecoder) {
      final _StreamingSession? session = await _StreamingSession.open(
        demuxer,
        start,
      );
      if (session != null) {
        _audio[handle] = session;
        return (
          handle: handle,
          sampleRate: session.rate,
          channels: session.channels,
          granule: demuxer.track.codec.startsWith('mp4a') ? 1024 : null,
          leadIn: (demuxer.leadIn.inMicroseconds * session.rate / 1000000)
              .round(),
          end: session._endFrame,
        );
      }
    }
    Duration? duration = demuxer?.duration;
    if (duration == null) {
      try {
        final double seconds = (await _open(location)).duration;
        if (seconds.isFinite) {
          duration = Duration(microseconds: (seconds * 1000000).round());
        }
      } on PlatformException {
        // Decoded whole below, which says itself whether it can.
      }
    }
    if (duration == null || duration > wholeDecodeLimit) {
      throw PlatformException(
        code: 'tooLong',
        message: !hasAudioDecoder
            ? 'this browser has no WebCodecs to read the file in pieces'
            : demuxer == null
            ? 'there is no demuxer for this container to read it in pieces'
            : 'the browser has no decoder for ${demuxer.track.codec}',
      );
    }
    final _AudioSession session = await _WholeSession.open(
      blob,
      start,
      sampleRate,
    );
    _audio[handle] = session;
    return (
      handle: handle,
      sampleRate: session.rate,
      channels: session.channels,
      granule: null,
      leadIn: 0,
      end: null,
    );
  }

  @override
  Future<AudioBlock?> audioRead(int handle, {required int frames}) {
    final _AudioSession? session = _audio[handle];
    if (session == null) {
      throw PlatformException(code: 'failed', message: 'the reader is closed');
    }
    return session.read(frames);
  }

  @override
  Future<void> audioClose(int handle) async => _audio.remove(handle)?.close();

  Future<web.HTMLVideoElement> _open(String location) async {
    final web.Blob blob = await _blob(location);
    final web.HTMLVideoElement video = web.HTMLVideoElement()
      ..muted = true
      ..preload = 'auto';
    final Completer<void> ready = Completer<void>();
    void loaded(web.Event _) {
      if (!ready.isCompleted) ready.complete();
    }

    void failed(web.Event _) {
      if (!ready.isCompleted) {
        final web.MediaError? error = video.error;
        ready.completeError(
          PlatformException(
            code: 'unsupported',
            message:
                'the browser cannot play this video '
                '(${error?.code}: ${error?.message})',
          ),
        );
      }
    }

    video.addEventListener('loadeddata', loaded.toJS);
    video.addEventListener('error', failed.toJS);
    // A Blob seeks; a server without range requests would leave every
    // frame on the first one.
    video.src = web.URL.createObjectURL(blob);
    video.load();
    await ready.future.timeout(
      const Duration(seconds: 30),
      onTimeout: () => throw PlatformException(
        code: 'failed',
        message: 'the video did not load within 30 s',
      ),
    );
    return video;
  }

  @override
  Future<int> framesOpen(String location) async {
    final web.HTMLVideoElement video = await _open(location);
    if (video.videoWidth == 0) {
      throw PlatformException(
        code: 'unsupported',
        message: 'the file has no video',
      );
    }
    final int handle = _next++;
    _videos[handle] = video;
    return handle;
  }

  @override
  Future<FrameRead> frameAt(
    int handle, {
    required Duration time,
    required bool exact,
    int? maxWidth,
    required MediaImageFormat format,
  }) async {
    final web.HTMLVideoElement? video = _videos[handle];
    if (video == null) {
      throw PlatformException(code: 'failed', message: 'the reader is closed');
    }
    final double seconds = time.inMicroseconds / 1000000;
    double? presented;
    if ((video.currentTime - seconds).abs() > 0.0005) {
      // `seeked` says the position is reached, not that its frame is on the
      // element: drawn right then, the canvas gets the frame before. The
      // frame callback fires once the new frame is presented.
      final Completer<void> sought = Completer<void>();
      final Completer<void> shown = Completer<void>();
      void onSeeked(web.Event _) {
        if (!sought.isCompleted) sought.complete();
      }

      void onFrame(JSNumber now, JSObject metadata) {
        presented =
            (metadata.getProperty('mediaTime'.toJS) as JSNumber).toDartDouble;
        if (!shown.isCompleted) shown.complete();
      }

      video.requestVideoFrameCallback(onFrame.toJS);
      final JSFunction listener = onSeeked.toJS;
      video.addEventListener('seeked', listener);
      video.currentTime = seconds;
      try {
        await sought.future.timeout(const Duration(seconds: 30));
        // No callback comes when the frame is the one already shown.
        await shown.future.timeout(
          const Duration(milliseconds: 500),
          onTimeout: () {},
        );
      } finally {
        video.removeEventListener('seeked', listener);
      }
    }
    int width = video.videoWidth;
    int height = video.videoHeight;
    if (maxWidth != null && maxWidth > 0 && maxWidth < width) {
      height = (height * maxWidth / width).round();
      width = maxWidth;
    }
    final web.HTMLCanvasElement canvas = web.HTMLCanvasElement()
      ..width = width
      ..height = height;
    (canvas.getContext('2d')! as web.CanvasRenderingContext2D).drawImage(
      video,
      0,
      0,
      width,
      height,
    );
    final Completer<web.Blob?> encoded = Completer<web.Blob?>();
    void taken(web.Blob? blob) => encoded.complete(blob);
    canvas.toBlob(
      taken.toJS,
      format == MediaImageFormat.png ? 'image/png' : 'image/jpeg',
      0.8.toJS,
    );
    final web.Blob? picture = await encoded.future;
    if (picture == null) {
      throw PlatformException(
        code: 'failed',
        message: 'the browser gave no picture',
      );
    }
    final JSArrayBuffer bytes = await picture.arrayBuffer().toDart;
    return (
      bytes: bytes.toDart.asUint8List(),
      width: width,
      height: height,
      time: Duration(
        microseconds: ((presented ?? video.currentTime) * 1000000).round(),
      ),
    );
  }

  @override
  Future<void> framesClose(int handle) async {
    final web.HTMLVideoElement? video = _videos.remove(handle);
    if (video != null) {
      final String src = video.src;
      video.removeAttribute('src');
      video.load();
      if (src.startsWith('blob:')) web.URL.revokeObjectURL(src);
    }
  }

  @override
  Future<int> wavOpen(String path) =>
      throw UnsupportedError('A browser has no files.');

  @override
  Future<void> wavWrite(int handle, Uint8List pcm16) =>
      throw UnsupportedError('A browser has no files.');

  @override
  Future<int> wavClose(int handle, PcmFormat format) =>
      throw UnsupportedError('A browser has no files.');
}

/// A Blob read slice by slice.
final class _BlobReader implements MediaByteReader {
  _BlobReader(this._blob);

  final web.Blob _blob;

  @override
  int get length => _blob.size;

  @override
  Future<Uint8List> read(int offset, int count) async {
    if (offset >= length) return Uint8List(0);
    final int end = offset + count > length ? length : offset + count;
    final JSArrayBuffer buffer = await _blob
        .slice(offset, end)
        .arrayBuffer()
        .toDart;
    return buffer.toDart.asUint8List();
  }
}

/// An open sound reader of the browser.
abstract class _AudioSession {
  int get rate;
  int get channels;
  Future<AudioBlock?> read(int frames);
  void close();
}

/// A file read in pieces: the demuxer's packets through `AudioDecoder`.
final class _StreamingSession implements _AudioSession {
  _StreamingSession._(this._decoder, this._packets, this.rate, this.channels);

  /// A session over [demuxer] from [start]; null when the browser has no
  /// decoder for the track.
  static Future<_StreamingSession?> open(
    AudioDemuxer demuxer,
    Duration start,
  ) async {
    final DemuxedAudioTrack track = demuxer.track;
    final bool opus = track.codec == 'opus';
    Uint8List? description = track.description;
    int opusDelay = 0;
    if (opus && description != null && description.length >= 12) {
      // Chrome drops the pre-skip from the first output of every decoder,
      // also one that starts in the middle of the file, and keeps the
      // chunk's time on it. The packets' times already carry the delay
      // (the demuxer takes it off), so the decoder is told there is none.
      opusDelay = description[10] | (description[11] << 8);
      description = Uint8List.fromList(description)
        ..[10] = 0
        ..[11] = 0;
    }
    // An absent description is left out: the browser refuses a null one.
    final AudioDecoderConfig config = description == null
        ? AudioDecoderConfig(
            codec: track.codec,
            sampleRate: track.sampleRate,
            numberOfChannels: track.channels,
          )
        : AudioDecoderConfig(
            codec: track.codec,
            sampleRate: track.sampleRate,
            numberOfChannels: track.channels,
            description: description.toJS,
          );
    try {
      final AudioDecoderSupport support = await AudioDecoder.isConfigSupported(
        config,
      ).toDart;
      if (!support.supported) return null;
    } on Object {
      // A codec name WebCodecs does not know (a QuickTime four-character
      // code): no decoder.
      return null;
    }
    final List<AudioData> decoded = [];
    Object? failure;
    void output(AudioData data) => decoded.add(data);
    void error(JSObject e) => failure = e;
    final AudioDecoder decoder = AudioDecoder(
      AudioDecoderInit(output: output.toJS, error: error.toJS),
    )..configure(config);
    final _StreamingSession session = _StreamingSession._(
      decoder,
      StreamIterator(demuxer.packets(start: start)),
      track.sampleRate,
      track.channels,
    );
    session._decoded = decoded;
    session._failure = () => failure;
    if (opus) session._opusDelay = opusDelay;
    session._opus = opus;
    final Duration? end = await demuxer.mediaEnd();
    if (end != null) {
      session._endFrame = (end.inMicroseconds * track.sampleRate / 1000000)
          .round();
    }
    return session;
  }

  final AudioDecoder _decoder;
  final StreamIterator<List<PacketData>> _packets;

  @override
  int rate;

  @override
  int channels;

  late List<AudioData> _decoded;
  late Object? Function() _failure;
  bool _ended = false;
  int _queued = 0;
  int? _expected;
  int _lastLabel = -1 << 62;

  /// Whether the track is Opus, whose first block is put on its packets'
  /// grid: WebM and Matroska keep the packets' times in whole milliseconds,
  /// a millisecond off the 20 ms grid after a while.
  bool _opus = false;

  /// Opus's pre-skip in frames at 48 kHz: the grid starts that far before
  /// the media.
  int _opusDelay = 0;

  /// The first packet's length in frames at 48 kHz (Opus).
  int? _opusPacketFrames;

  @override
  Future<AudioBlock?> read(int frames) async {
    while (_queued < frames && !_ended) {
      if (await _packets.moveNext()) {
        for (final PacketData p in _packets.current) {
          if (_opus) _opusPacketFrames ??= opusPacketFrames(p.data);
          final Duration? discard = p.packet.discardEnd;
          if (discard != null) _endAt(p, discard);
          _decoder.decode(
            EncodedAudioChunk(
              EncodedAudioChunkInit(
                type: 'key',
                timestamp: p.packet.timestamp.inMicroseconds,
                data: p.data.toJS,
              ),
            ),
          );
        }
      } else {
        _ended = true;
      }
      // Every chunk given is decoded before the next batch is read.
      await _decoder.flush().toDart;
      final Object? failure = _failure();
      if (failure != null) {
        throw PlatformException(
          code: 'failed',
          message: 'the decoder failed: $failure',
        );
      }
      _queued = 0;
      for (final AudioData d in _decoded) {
        _queued += d.numberOfFrames;
      }
    }
    if (_decoded.isEmpty) return null;
    // The decoded pieces, interleaved, placed by the first one's time; a
    // piece that repeats a time (laced frames share their block's) follows
    // on.
    int total = 0;
    for (final AudioData d in _decoded) {
      total += d.numberOfFrames;
    }
    final Float32List samples = Float32List(total * channels);
    int at = 0;
    int? first;
    for (final AudioData d in _decoded) {
      rate = d.sampleRate;
      final int label = (d.timestamp * rate / 1000000).round();
      int position = label;
      final int? grid = _opusPacketFrames;
      if (first == null && _expected == null && grid != null && grid > 0) {
        position = _onGrid(
          label,
          grid * rate ~/ 48000,
          _opusDelay * rate ~/ 48000,
        );
      }
      final int? expected = _expected;
      if (expected != null && label <= _lastLabel) position = expected;
      _lastLabel = label;
      first ??= position;
      final int n = d.numberOfFrames;
      final int c = d.numberOfChannels;
      final JSFloat32Array buffer = JSFloat32Array.withLength(n);
      for (int ch = 0; ch < channels; ch++) {
        d.copyTo(
          buffer,
          AudioDataCopyToOptions(
            planeIndex: ch < c ? ch : c - 1,
            format: 'f32-planar',
          ),
        );
        final Float32List plane = buffer.toDart;
        for (int i = 0; i < n; i++) {
          samples[(at + i) * channels + ch] = plane[i];
        }
      }
      d.close();
      at += n;
      _expected = position + n;
    }
    _decoded.clear();
    _queued = 0;
    final int? end = _endFrame;
    if (end != null && first! + total > end) {
      // The codec's padding after the media's end.
      if (first >= end) return null;
      return (
        position: first,
        samples: Float32List.sublistView(samples, 0, (end - first) * channels),
      );
    }
    return (position: first!, samples: samples);
  }

  /// Where the sound ends, in frames, where the container says exactly
  /// ([AudioDemuxer.mediaEnd], or the padding marked on the last packet as
  /// it is read): the codec's padding after it is cut.
  int? _endFrame;

  /// The media ends [discard] before the end of [p]'s packet.
  void _endAt(PacketData p, Duration discard) {
    final int? opusFrames = _opus ? opusPacketFrames(p.data) : null;
    final Duration? length = opusFrames != null
        ? Duration(microseconds: opusFrames * 1000000 ~/ 48000)
        : p.packet.duration;
    if (length == null) return;
    final Duration end = p.packet.timestamp + length - discard;
    _endFrame = (end.inMicroseconds * rate / 1000000).round();
  }

  /// [position] put on the grid of [grid] frames that starts [delay] frames
  /// before the media, when it lies within a millisecond of it.
  int _onGrid(int position, int grid, int delay) {
    final int off = (position + delay) % grid;
    final int tolerance = rate ~/ 1000 + 1;
    if (off <= tolerance) return position - off;
    if (grid - off <= tolerance) return position + grid - off;
    return position;
  }

  @override
  void close() {
    if (_decoder.state != 'closed') _decoder.close();
    for (final AudioData d in _decoded) {
      d.close();
    }
    _decoded.clear();
    unawaited(_packets.cancel());
  }
}

/// A file decoded whole by Web Audio at the rate asked for.
final class _WholeSession implements _AudioSession {
  _WholeSession._(this._channels, this.rate, this._position);

  static Future<_WholeSession> open(
    web.Blob blob,
    Duration start,
    int sampleRate,
  ) async {
    final JSArrayBuffer encoded = await blob.arrayBuffer().toDart;
    final web.AudioContext context = web.AudioContext(
      web.AudioContextOptions(sampleRate: sampleRate.toDouble()),
    );
    try {
      final web.AudioBuffer buffer;
      try {
        buffer = await context.decodeAudioData(encoded).toDart;
      } on Object catch (error) {
        throw PlatformException(
          code: 'unsupported',
          message: 'the browser cannot decode this sound: $error',
        );
      }
      return _WholeSession._(
        [
          for (int c = 0; c < buffer.numberOfChannels; c++)
            buffer.getChannelData(c).toDart,
        ],
        sampleRate,
        (start.inMicroseconds * sampleRate) ~/ 1000000,
      );
    } finally {
      await context.close().toDart;
    }
  }

  final List<Float32List> _channels;

  @override
  final int rate;

  int _position;

  @override
  int get channels => _channels.length;

  @override
  Future<AudioBlock?> read(int frames) async {
    final int length = _channels.first.length;
    if (_position >= length) return null;
    final int end = _position + frames > length ? length : _position + frames;
    final Float32List samples = Float32List((end - _position) * channels);
    for (int f = _position; f < end; f++) {
      for (int c = 0; c < channels; c++) {
        samples[(f - _position) * channels + c] = _channels[c][f];
      }
    }
    final AudioBlock block = (position: _position, samples: samples);
    _position = end;
    return block;
  }

  @override
  void close() => _channels.clear();
}
