/// What the recorder needs from the platform beyond `record`: where files
/// go, which programs are installed, writing a WAV and reading a recording
/// back. `io.dart` has the host for a program with a file system,
/// `web.dart` the browser's.
library;

import 'dart:typed_data';

import 'package:tom_media_model/tom_media_model.dart';

import 'platform.dart';

/// The platform side of [RecordAudioRecorder] that `record` does not cover.
abstract interface class RecordHost {
  /// A new path for a recording in [format]; null in the browser, which
  /// keeps a recording as a blob.
  Future<String?> newRecordingPath(AudioFileFormat format);

  /// The programs the platform's recording needs that are not installed,
  /// by name (`parecord`, `ffmpeg` on Linux); empty where nothing is
  /// needed.
  Future<List<String>> missingPrograms(RecorderPlatform platform);

  /// A WAV this package writes from the raw samples, at [path] (null in the
  /// browser: in memory).
  Future<WavSink> openWav(String? path);

  /// The bytes of the recording at [location] (a path, or a blob URL in the
  /// browser), to read its header back; null when they cannot be read.
  Future<MediaByteReader?> reader(String location);

  /// Deletes what is at [location]; nothing when there is nothing.
  Future<void> delete(String location);
}

/// A WAV being written: the sound arrives as 16-bit little-endian samples,
/// the header is written at the end, when the format is certain.
abstract interface class WavSink {
  /// Appends sound.
  void add(Uint8List pcm16);

  /// Writes the header for [format], closes the file and gives the
  /// recording.
  Future<MediaSource> close(PcmFormat format);

  /// Closes and deletes what was written.
  Future<void> discard();
}
