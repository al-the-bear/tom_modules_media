/// The calls the extractor makes into the platform, behind an interface so a
/// test, or the browser, stands in for the native code.
library;

import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:tom_media_model/tom_media_model.dart';

import 'demux/demuxer.dart';

/// An open sound reader: the format the platform decodes to; the codec's
/// frame length in frames where it is known (1024 for AAC), on whose grid
/// the decoded blocks lie; the frames the decoded sound runs before the
/// media starts (the codec's priming), where that grid starts; and the frame
/// the sound ends at, where the file states it (the codec's padding after it
/// is cut).
typedef AudioOpened = ({
  int handle,
  int sampleRate,
  int channels,
  int? granule,
  int leadIn,
  int? end,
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

  /// Per open reader: its channel count.
  final Map<int, int> _channels = {};

  /// Per open reader: blocks read ahead, handed out next.
  final Map<int, List<AudioBlock>> _ahead = {};

  /// The readers whose first blocks were looked at.
  final Set<int> _started = {};

  /// Per open reader: the platform's stamp of the last block, where that
  /// block ended, and whether it repeated the stamp before it.
  final Map<int, int> _stamps = {};
  final Map<int, int> _ends = {};
  final Map<int, bool> _repeats = {};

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
    int? end;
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
      // Where the platform's positions lie against the movie's timeline:
      // what its decoder took off (the media start, the codec's priming) and
      // put in front (an empty edit) of the container's own times.
      final int delay = (demuxer.delay.inMicroseconds * rate / 1000000).round();
      final int shift = switch (answer['edits']) {
        // The container's own times.
        'ignored' => leadIn,
        // Media Foundation: the media start applied when the edit list has
        // more than one entry (an empty edit first), never the empty edit.
        'mediaStartIfSeveral' => demuxer.editCount > 1 ? -delay : leadIn,
        // The movie's timeline (and a platform that does not say).
        _ => 0,
      };
      if (shift != 0) _shifts[handle] = shift;
      // Not every decoder cuts the codec's padding after the end (Media
      // Foundation keeps WebM's): the extractor stops there.
      final Duration? stated = await demuxer.mediaEnd();
      if (stated != null) {
        end = (stated.inMicroseconds * rate / 1000000).round();
      }
    }
    _channels[handle] = answer['channels']! as int;
    return (
      handle: handle,
      sampleRate: rate,
      channels: answer['channels']! as int,
      granule: granule,
      leadIn: leadIn,
      end: end,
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
    final List<AudioBlock>? ahead = _ahead[handle];
    if (ahead != null && ahead.isNotEmpty) return ahead.removeAt(0);
    final AudioBlock? block = await _follow(handle, frames);
    if (block == null || !_started.add(handle)) return block;
    // The first blocks stamped alike may also be times before the start
    // clamped to 0 (Media Foundation, where the media start falls after the
    // first packets): then the block stamped otherwise after them starts
    // inside them, and they lie back to back before it.
    final List<AudioBlock> run = [block];
    AudioBlock? next;
    while (true) {
      next = await _follow(handle, frames);
      if (next == null || !(_repeats[handle] ?? false)) break;
      run.add(next);
    }
    final int channels = _channels[handle] ?? 1;
    final AudioBlock last = run.last;
    final int end = last.position + last.samples.length ~/ channels;
    if (run.length > 1 && next != null && next.position < end) {
      int position = next.position;
      for (int i = run.length - 1; i >= 0; i--) {
        position -= run[i].samples.length ~/ channels;
        run[i] = (position: position, samples: run[i].samples);
      }
    }
    _ahead[handle] = [...run.skip(1), ?next];
    return run.first;
  }

  /// The platform's next block. A block stamped as the one before follows
  /// on from it: a platform may stamp every frame of one packet with the
  /// packet's time (Media Foundation does with AMR's frames).
  Future<AudioBlock?> _follow(int handle, int frames) async {
    final AudioBlock? block = await _read(handle, frames);
    if (block == null) return null;
    final int? stamp = _stamps[handle];
    final int? end = _ends[handle];
    _stamps[handle] = block.position;
    final bool repeat = stamp == block.position && end != null;
    _repeats[handle] = repeat;
    final int position = repeat ? end : block.position;
    _ends[handle] = position + block.samples.length ~/ (_channels[handle] ?? 1);
    return (position: position, samples: block.samples);
  }

  /// The platform's next block, its position moved onto the movie's
  /// timeline.
  Future<AudioBlock?> _read(int handle, int frames) async {
    final Map<String, Object?> answer = await _call('audioRead', {
      'handle': handle,
      'frames': frames,
    });
    final Object? samples = answer['samples'];
    if (samples == null) return null;
    return (
      position: (answer['position']! as int) - (_shifts[handle] ?? 0),
      samples: samples as Float32List,
    );
  }

  @override
  Future<void> audioClose(int handle) {
    _shifts.remove(handle);
    _channels.remove(handle);
    _ahead.remove(handle);
    _started.remove(handle);
    _stamps.remove(handle);
    _ends.remove(handle);
    _repeats.remove(handle);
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
