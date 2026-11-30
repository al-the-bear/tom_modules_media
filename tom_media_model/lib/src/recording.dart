/// Recording: devices, what is asked for, and what was recorded.
library;

import 'audio.dart';
import 'json.dart';
import 'source.dart';

/// What a recording device records.
enum MediaDeviceKind { microphone, camera }

/// A microphone or a camera, as the platform lists it.
final class MediaDevice {
  const MediaDevice({
    required this.id,
    required this.label,
    required this.kind,
  });

  /// Reads the JSON form written by [toJson].
  factory MediaDevice.fromJson(JsonMap json) => MediaDevice(
    id: jsonRequired<String>(json, 'id'),
    label: jsonRequired<String>(json, 'label'),
    kind: enumFromJson(MediaDeviceKind.values, json, 'kind'),
  );

  /// The platform's identifier: stable for a session, not across machines.
  final String id;

  /// The name to show.
  final String label;

  final MediaDeviceKind kind;

  JsonMap toJson() => {'id': id, 'label': label, 'kind': kind.name};

  @override
  bool operator ==(Object other) =>
      other is MediaDevice &&
      other.id == id &&
      other.label == label &&
      other.kind == kind;

  @override
  int get hashCode => Object.hash(id, label, kind);

  @override
  String toString() => '${kind.name} "$label"';
}

/// What an audio recording is asked to be. The platform may deliver
/// something else (a mono microphone records mono): the [MediaRecording]
/// says what was recorded.
final class AudioRecordingSettings {
  const AudioRecordingSettings({
    this.format = AudioFileFormat.aacLc,
    this.sampleRate = 44100,
    this.channels = 1,
    this.bitRate,
    this.device,
  });

  /// Reads the JSON form written by [toJson].
  factory AudioRecordingSettings.fromJson(JsonMap json) =>
      AudioRecordingSettings(
        format: enumFromJson(AudioFileFormat.values, json, 'format'),
        sampleRate: jsonRequired<int>(json, 'sampleRate'),
        channels: jsonRequired<int>(json, 'channels'),
        bitRate: jsonOptional<int>(json, 'bitRate'),
        device: json['device'] == null
            ? null
            : MediaDevice.fromJson(
                jsonRequired<Map<Object?, Object?>>(json, 'device').cast(),
              ),
      );

  final AudioFileFormat format;
  final int sampleRate;
  final int channels;

  /// Bits a second of a compressed format; null leaves it to the platform.
  final int? bitRate;

  /// The microphone; null takes the system's default.
  final MediaDevice? device;

  JsonMap toJson() => {
    'format': format.name,
    'sampleRate': sampleRate,
    'channels': channels,
    if (bitRate != null) 'bitRate': bitRate,
    if (device != null) 'device': device!.toJson(),
  };

  @override
  bool operator ==(Object other) =>
      other is AudioRecordingSettings &&
      other.format == format &&
      other.sampleRate == sampleRate &&
      other.channels == channels &&
      other.bitRate == bitRate &&
      other.device == device;

  @override
  int get hashCode =>
      Object.hash(format, sampleRate, channels, bitRate, device);

  @override
  String toString() => 'AudioRecordingSettings(${toJson()})';
}

/// What a video recording is asked to be: a size in pixels, not a preset
/// (the same preset is a different picture on different platforms).
final class VideoRecordingSettings {
  const VideoRecordingSettings({
    this.width = 1280,
    this.height = 720,
    this.frameRate,
    this.withAudio = true,
    this.camera,
    this.microphone,
  });

  /// Reads the JSON form written by [toJson].
  factory VideoRecordingSettings.fromJson(JsonMap json) {
    MediaDevice? device(String key) => json[key] == null
        ? null
        : MediaDevice.fromJson(
            jsonRequired<Map<Object?, Object?>>(json, key).cast(),
          );
    return VideoRecordingSettings(
      width: jsonRequired<int>(json, 'width'),
      height: jsonRequired<int>(json, 'height'),
      frameRate: jsonOptional<double>(json, 'frameRate'),
      withAudio: jsonRequired<bool>(json, 'withAudio'),
      camera: device('camera'),
      microphone: device('microphone'),
    );
  }

  /// The picture's width asked for; the platform takes the nearest it has.
  final int width;

  /// The picture's height asked for.
  final int height;

  /// Frames a second; null leaves it to the platform.
  final double? frameRate;

  /// Whether sound is recorded with the picture.
  final bool withAudio;

  /// The camera; null takes the first.
  final MediaDevice? camera;

  /// The microphone; null takes the system's default.
  final MediaDevice? microphone;

  JsonMap toJson() => {
    'width': width,
    'height': height,
    if (frameRate != null) 'frameRate': frameRate,
    'withAudio': withAudio,
    if (camera != null) 'camera': camera!.toJson(),
    if (microphone != null) 'microphone': microphone!.toJson(),
  };

  @override
  bool operator ==(Object other) =>
      other is VideoRecordingSettings &&
      other.width == width &&
      other.height == height &&
      other.frameRate == frameRate &&
      other.withAudio == withAudio &&
      other.camera == camera &&
      other.microphone == microphone;

  @override
  int get hashCode =>
      Object.hash(width, height, frameRate, withAudio, camera, microphone);

  @override
  String toString() => 'VideoRecordingSettings(${toJson()})';
}

/// A recording that was made: where it is, and what it is as recorded, which
/// need not be what was asked for.
final class MediaRecording {
  const MediaRecording({
    required this.source,
    required this.duration,
    required this.mimeType,
    this.sizeBytes,
    this.sampleRate,
    this.channels,
    this.width,
    this.height,
  });

  /// Reads the JSON form written by [toJson].
  factory MediaRecording.fromJson(JsonMap json) => MediaRecording(
    source: MediaSource.fromJson(
      jsonRequired<Map<Object?, Object?>>(json, 'source').cast(),
    ),
    duration: jsonDuration(json, 'durationMs'),
    mimeType: jsonRequired<String>(json, 'mimeType'),
    sizeBytes: jsonOptional<int>(json, 'sizeBytes'),
    sampleRate: jsonOptional<int>(json, 'sampleRate'),
    channels: jsonOptional<int>(json, 'channels'),
    width: jsonOptional<int>(json, 'width'),
    height: jsonOptional<int>(json, 'height'),
  );

  /// The recording: a file, or in the browser a blob URL or bytes.
  final MediaSource source;

  /// How long was recorded, pauses left out.
  final Duration duration;

  /// The media type as recorded (`audio/mp4`, `video/webm`).
  final String mimeType;

  final int? sizeBytes;

  /// Sample frames a second of the sound, as recorded.
  final int? sampleRate;

  /// Channels of the sound, as recorded.
  final int? channels;

  /// Width of the picture as recorded; null for sound alone.
  final int? width;

  /// Height of the picture as recorded; null for sound alone.
  final int? height;

  /// Whether this recording has a picture.
  bool get isVideo => width != null && height != null;

  JsonMap toJson() => {
    'source': source.toJson(),
    'durationMs': durationToJson(duration),
    'mimeType': mimeType,
    if (sizeBytes != null) 'sizeBytes': sizeBytes,
    if (sampleRate != null) 'sampleRate': sampleRate,
    if (channels != null) 'channels': channels,
    if (width != null) 'width': width,
    if (height != null) 'height': height,
  };

  @override
  bool operator ==(Object other) =>
      other is MediaRecording &&
      other.source == source &&
      other.duration == duration &&
      other.mimeType == mimeType &&
      other.sizeBytes == sizeBytes &&
      other.sampleRate == sampleRate &&
      other.channels == channels &&
      other.width == width &&
      other.height == height;

  @override
  int get hashCode => Object.hash(
    source,
    duration,
    mimeType,
    sizeBytes,
    sampleRate,
    channels,
    width,
    height,
  );

  @override
  String toString() => 'MediaRecording(${source.label}, $duration, $mimeType)';
}

/// The level of the sound being recorded, about ten times a second.
final class AudioLevel {
  const AudioLevel({required this.dbfs, required this.at});

  /// Reads the JSON form written by [toJson].
  factory AudioLevel.fromJson(JsonMap json) => AudioLevel(
    dbfs: jsonRequired<double>(json, 'dbfs'),
    at: jsonDuration(json, 'atMs'),
  );

  /// The lowest level a meter shows: digital silence is reported as this.
  static const double floorDbfs = -160;

  /// The level in decibels below full scale: 0 is the loudest a sample can
  /// be, [floorDbfs] is silence.
  final double dbfs;

  /// The recording time this level was measured at.
  final Duration at;

  /// [dbfs] on a meter of [range] decibels, between 0 (silent) and 1 (full
  /// scale).
  double meter({double range = 60}) => ((dbfs + range) / range).clamp(0.0, 1.0);

  JsonMap toJson() => {'dbfs': dbfs, 'atMs': durationToJson(at)};

  @override
  bool operator ==(Object other) =>
      other is AudioLevel && other.dbfs == dbfs && other.at == at;

  @override
  int get hashCode => Object.hash(dbfs, at);

  @override
  String toString() => '${dbfs.toStringAsFixed(1)} dBFS at $at';
}
