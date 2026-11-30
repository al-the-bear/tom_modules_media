/// Audio as samples: the format, and chunks of a stream.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'json.dart';

/// The format of uncompressed sound: how many sample frames a second and how
/// many channels each frame has.
final class PcmFormat {
  const PcmFormat({required this.sampleRate, this.channels = 1})
    : assert(sampleRate > 0),
      assert(channels > 0);

  /// Reads the JSON form written by [toJson].
  factory PcmFormat.fromJson(JsonMap json) => PcmFormat(
    sampleRate: jsonRequired<int>(json, 'sampleRate'),
    channels: jsonRequired<int>(json, 'channels'),
  );

  /// 16 kHz mono: what speech models take.
  static const PcmFormat speech = PcmFormat(sampleRate: 16000);

  /// Sample frames a second.
  final int sampleRate;

  /// Channels in a frame: 1 mono, 2 stereo.
  final int channels;

  /// The time [frames] sample frames take.
  Duration durationOf(int frames) =>
      Duration(microseconds: (frames * 1000000 / sampleRate).round());

  /// The sample frames in [time], rounded down.
  int framesIn(Duration time) => time.inMicroseconds * sampleRate ~/ 1000000;

  JsonMap toJson() => {'sampleRate': sampleRate, 'channels': channels};

  @override
  bool operator ==(Object other) =>
      other is PcmFormat &&
      other.sampleRate == sampleRate &&
      other.channels == channels;

  @override
  int get hashCode => Object.hash(sampleRate, channels);

  @override
  String toString() => '$sampleRate Hz, $channels ch';
}

/// A piece of a stream of sound: samples between -1 and 1, the channels of
/// each frame one after the other (interleaved), with the time it starts at
/// in its source.
///
/// Sound is exchanged in chunks so that a long file is never held whole. The
/// chunks of one stream follow each other without gap or overlap: the next
/// starts at [end].
final class AudioChunk {
  AudioChunk({
    required this.format,
    required this.samples,
    this.start = Duration.zero,
  }) : assert(samples.length % format.channels == 0);

  /// A chunk from signed 16-bit little-endian samples, as platforms hand
  /// them out.
  factory AudioChunk.fromInt16Bytes(
    Uint8List bytes, {
    required PcmFormat format,
    Duration start = Duration.zero,
  }) {
    final ByteData data = ByteData.sublistView(bytes);
    final int count = bytes.length ~/ 2;
    final Float32List samples = Float32List(count);
    for (int i = 0; i < count; i++) {
      samples[i] = data.getInt16(i * 2, Endian.little) / 32768;
    }
    return AudioChunk(format: format, samples: samples, start: start);
  }

  /// Reads the JSON form written by [toJson].
  factory AudioChunk.fromJson(JsonMap json) {
    final PcmFormat format = PcmFormat.fromJson(
      jsonRequired<Map<Object?, Object?>>(json, 'format').cast(),
    );
    final Float32List samples = jsonFloats(json, 'samples');
    if (samples.length % format.channels != 0) {
      throw MediaJsonException(
        '"samples" is not a whole number of frames of '
        '${format.channels} channels',
        json,
      );
    }
    return AudioChunk(
      format: format,
      samples: samples,
      start: jsonDuration(json, 'startMs'),
    );
  }

  final PcmFormat format;

  /// The samples, interleaved, each between -1 and 1.
  final Float32List samples;

  /// Where this chunk starts in its source.
  final Duration start;

  /// Sample frames in this chunk.
  int get frames => samples.length ~/ format.channels;

  /// The time this chunk covers.
  Duration get duration => format.durationOf(frames);

  /// Where this chunk ends, and the next of its stream starts.
  Duration get end => start + duration;

  /// The samples of one channel.
  Float32List channel(int index) {
    RangeError.checkValidIndex(index, this, 'index', format.channels);
    if (format.channels == 1) {
      return samples;
    }
    final Float32List out = Float32List(frames);
    for (int f = 0; f < out.length; f++) {
      out[f] = samples[f * format.channels + index];
    }
    return out;
  }

  /// This chunk with its channels averaged into one.
  AudioChunk toMono() {
    final int channels = format.channels;
    if (channels == 1) {
      return this;
    }
    final Float32List out = Float32List(frames);
    for (int f = 0; f < out.length; f++) {
      double sum = 0;
      for (int c = 0; c < channels; c++) {
        sum += samples[f * channels + c];
      }
      out[f] = sum / channels;
    }
    return AudioChunk(
      format: PcmFormat(sampleRate: format.sampleRate),
      samples: out,
      start: start,
    );
  }

  /// The samples as signed 16-bit little-endian bytes, clipped at full scale.
  Uint8List toInt16Bytes() {
    final ByteData data = ByteData(samples.length * 2);
    for (int i = 0; i < samples.length; i++) {
      final int value = math.max(
        -32768,
        math.min(32767, (samples[i] * 32768).round()),
      );
      data.setInt16(i * 2, value, Endian.little);
    }
    return data.buffer.asUint8List();
  }

  JsonMap toJson() => {
    'format': format.toJson(),
    'startMs': durationToJson(start),
    'samples': floatsToJson(samples),
  };

  @override
  bool operator ==(Object other) =>
      other is AudioChunk &&
      other.format == format &&
      other.start == start &&
      listEquals(other.samples, samples);

  @override
  int get hashCode => Object.hash(format, start, samples.length);

  @override
  String toString() => 'AudioChunk($format, $frames frames at $start)';
}

/// The format of a sound file a recording is written as.
enum AudioFileFormat {
  /// AAC-LC in an MPEG-4 file: the compressed format every native platform
  /// records.
  aacLc('m4a', 'audio/mp4'),

  /// Opus: in Ogg on Android and Linux, in WebM in the browser.
  opus('opus', 'audio/ogg'),

  /// FLAC, lossless.
  flac('flac', 'audio/flac'),

  /// Uncompressed 16-bit PCM in a WAV file: the format all platforms record.
  wav('wav', 'audio/wav');

  const AudioFileFormat(this.extension, this.mimeType);

  /// The usual file extension, without the dot.
  final String extension;

  /// The usual media type.
  final String mimeType;
}
