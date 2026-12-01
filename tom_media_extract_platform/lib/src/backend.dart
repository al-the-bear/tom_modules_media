/// The calls the extractor makes into the platform, behind an interface so a
/// test, or the browser, stands in for the native code.
library;

import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:tom_media_model/tom_media_model.dart';

import 'demux/demuxer.dart';

/// An open sound reader: the format the platform decodes to; the codec's
/// frame length in frames where it is known (1024 for AAC), on whose grid
/// the decoded blocks lie; and the frames the decoded sound runs before the
/// media starts (the codec's priming), where that grid starts.
typedef AudioOpened = ({
  int handle,
  int sampleRate,
  int channels,
  int? granule,
  int leadIn,
});

/// A decoded block: its first frame's index at the reader's rate, counted
/// from the start of the media, and its interleaved samples between -1 and 1.
typedef AudioBlock = ({int position, Float32List samples});

/// A frame as the platform gives it.
typedef FrameRead = ({Uint8List bytes, int width, int height, Duration? time});

/// What the platform can do: what is missing for some files, in words; and
/// whether long media are read in pieces.
typedef BackendCapabilities = ({
  List<String> requirements,
  bool streamsLongMedia,
  String? unavailable,
});

/// The platform side of [PlatformMediaExtractor]. Every call runs off the
/// platform's UI thread.
abstract interface class ExtractBackend {
  /// What the platform can do.
  Future<BackendCapabilities> capabilities();

  /// Whether the platform has files: without, [wavOpen] is not called and a
  /// WAV is handed back as bytes.
  bool get hasFiles;

  /// A location the platform can open for [source]: a path or a URL; bytes
  /// are put where the platform can read them.
  Future<String> locate(MediaSource source);

  /// What the platform says about the media at [location].
  Future<Map<String, Object?>> info(String location);

  /// Opens the sound of [location] at, or a little before, [start]. The
  /// platform decodes to [sampleRate] where it converts for free, else to the
  /// track's own rate; the answer says which.
  Future<AudioOpened> audioOpen(
    String location, {
    required Duration start,
    required int sampleRate,
  });

  /// The next decoded block, about [frames] frames long; null at the end.
  Future<AudioBlock?> audioRead(int handle, {required int frames});

  Future<void> audioClose(int handle);

  /// Opens [location] for frames; the reader stays open between them.
  Future<int> framesOpen(String location);

  /// The frame at [time]: the one shown then when [exact], else the nearest
  /// key frame.
  Future<FrameRead> frameAt(
    int handle, {
    required Duration time,
    required bool exact,
    int? maxWidth,
    required MediaImageFormat format,
  });

  Future<void> framesClose(int handle);

  /// A WAV file being written at [path], header last.
  Future<int> wavOpen(String path);

  /// Appends 16-bit little-endian samples.
  Future<void> wavWrite(int handle, Uint8List pcm16);

  /// Writes the header and closes the file; answers its size.
  Future<int> wavClose(int handle, PcmFormat format);
}

/// The [ExtractBackend] of the native platforms: one method channel to the
/// plugin's Swift, Kotlin or C++ code.
final class ChannelExtractBackend implements ExtractBackend {
  ChannelExtractBackend({
    this.fileReader,
    MethodChannel channel = const MethodChannel('tom_media_extract_platform'),
  }) : _channel = channel;

  final MethodChannel _channel;

  /// Reads a file of this device piece by piece; given, the sound's lead-in
  /// and codec grid are read from the file with this package's own
  /// demuxers (MP4 and QuickTime, WebM and Matroska), where the platform's
  /// decoder does not place the sound by them. The registration of a
  /// platform with files gives it.
  final MediaByteReader? Function(String path)? fileReader;

  /// Per open reader: the frames to take off the platform's positions.
  final Map<int, int> _shifts = {};

  /// Per open reader: the frame the sound ends at, where the file says.
  final Map<int, int> _ends = {};

  /// Per open reader: its channel count.
  final Map<int, int> _channels = {};

  Future<Map<String, Object?>> _call(
    String method, [
    Map<String, Object?> arguments = const {},
  ]) async {
    final Object? answer = await _channel.invokeMethod<Object?>(
      method,
      arguments,
    );
    return answer == null
        ? const {}
        : (answer as Map<Object?, Object?>).cast<String, Object?>();
  }

  @override
  bool get hasFiles => true;

  @override
  Future<BackendCapabilities> capabilities() async {
    final Map<String, Object?> answer = await _call('capabilities');
    return (
      requirements: [
        for (final Object? r in answer['requirements'] as List? ?? const [])
          r! as String,
      ],
      streamsLongMedia: true,
      unavailable: answer['unavailable'] as String?,
    );
  }

  @override
  Future<String> locate(MediaSource source) async => switch (source) {
    MediaFileSource(:final String path) => path,
    MediaUrlSource(:final Uri uri) =>
      uri.scheme == 'file' ? uri.toFilePath() : uri.toString(),
    MediaBytesSource(:final Uint8List bytes, :final String? name) =>
      (await _call('stage', {'bytes': bytes, 'name': name ?? 'media'}))['path']!
          as String,
  };

  @override
  Future<Map<String, Object?>> info(String location) =>
      _call('info', {'path': location});

  @override
  Future<AudioOpened> audioOpen(
    String location, {
    required Duration start,
    required int sampleRate,
  }) async {
    final Map<String, Object?> answer = await _call('audioOpen', {
      'path': location,
      'startUs': start.inMicroseconds,
      'sampleRate': sampleRate,
    });
    final int handle = answer['handle']! as int;
    final int rate = answer['sampleRate']! as int;
    int? granule = answer['granule'] as int?;
    int leadIn = 0;
    // A platform that seeks to any frame and gives exact positions (Apple's
    // AVAudioFile and AVAssetReader) needs no grid.
    final bool exact = answer['positionsExact'] == true;
    final AudioDemuxer? demuxer = exact ? null : await _demuxer(location);
    if (demuxer != null) {
      final DemuxedAudioTrack track = demuxer.track;
      leadIn = (demuxer.leadIn.inMicroseconds * rate / 1000000).round();
      if (track.codec.startsWith('mp4a')) {
        granule = 1024 * rate ~/ track.sampleRate;
      } else if (track.codec == 'opus') {
        final int? frames = await _firstOpusPacketFrames(demuxer);
        granule = frames == null ? null : frames * rate ~/ 48000;
      }
      // A decoder that hands out the priming at the container's own times
      // puts every block that much late.
      if (answer['leadInApplied'] == false) _shifts[handle] = leadIn;
      // Not every decoder cuts the codec's padding after the end (Media
      // Foundation keeps WebM's).
      final Duration? end = await demuxer.mediaEnd();
      if (end != null) {
        _ends[handle] = (end.inMicroseconds * rate / 1000000).round();
      }
    }
    _channels[handle] = answer['channels']! as int;
    return (
      handle: handle,
      sampleRate: rate,
      channels: answer['channels']! as int,
      granule: granule,
      leadIn: leadIn,
    );
  }

  Future<AudioDemuxer?> _demuxer(String location) async {
    final MediaByteReader? reader = fileReader?.call(location);
    if (reader == null) return null;
    try {
      return await openAudioDemuxer(reader);
    } on Object {
      // A container this package does not read: the platform's own times.
      return null;
    }
  }

  static Future<int?> _firstOpusPacketFrames(AudioDemuxer demuxer) async {
    await for (final List<PacketData> batch in demuxer.packets()) {
      if (batch.isNotEmpty) return opusPacketFrames(batch.first.data);
    }
    return null;
  }

  @override
  Future<AudioBlock?> audioRead(int handle, {required int frames}) async {
    final Map<String, Object?> answer = await _call('audioRead', {
      'handle': handle,
      'frames': frames,
    });
    final Object? samples = answer['samples'];
    if (samples == null) return null;
    final int position = (answer['position']! as int) - (_shifts[handle] ?? 0);
    final Float32List block = samples as Float32List;
    final int? end = _ends[handle];
    if (end != null) {
      final int channels = _channels[handle] ?? 1;
      if (position >= end) return null;
      if (position + block.length ~/ channels > end) {
        return (
          position: position,
          samples: Float32List.sublistView(
            block,
            0,
            (end - position) * channels,
          ),
        );
      }
    }
    return (position: position, samples: block);
  }

  @override
  Future<void> audioClose(int handle) {
    _shifts.remove(handle);
    _ends.remove(handle);
    _channels.remove(handle);
    return _call('audioClose', {'handle': handle});
  }

  @override
  Future<int> framesOpen(String location) async =>
      (await _call('framesOpen', {'path': location}))['handle']! as int;

  @override
  Future<FrameRead> frameAt(
    int handle, {
    required Duration time,
    required bool exact,
    int? maxWidth,
    required MediaImageFormat format,
  }) async {
    final Map<String, Object?> answer = await _call('frameAt', {
      'handle': handle,
      'timeUs': time.inMicroseconds,
      'exact': exact,
      'maxWidth': maxWidth ?? 0,
      'png': format == MediaImageFormat.png,
    });
    final Object? timeUs = answer['timeUs'];
    return (
      bytes: answer['bytes']! as Uint8List,
      width: answer['width']! as int,
      height: answer['height']! as int,
      time: timeUs == null ? null : Duration(microseconds: timeUs as int),
    );
  }

  @override
  Future<void> framesClose(int handle) =>
      _call('framesClose', {'handle': handle});

  @override
  Future<int> wavOpen(String path) async =>
      (await _call('wavOpen', {'path': path}))['handle']! as int;

  @override
  Future<void> wavWrite(int handle, Uint8List pcm16) =>
      _call('wavWrite', {'handle': handle, 'bytes': pcm16});

  @override
  Future<int> wavClose(int handle, PcmFormat format) async =>
      (await _call('wavClose', {
            'handle': handle,
            'sampleRate': format.sampleRate,
            'channels': format.channels,
          }))['size']!
          as int;
}
