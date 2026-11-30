/// The camera recorder's half for a program with a file system: a
/// recording's header is read back from its file, a recording thrown away
/// is deleted.
///
/// ```dart
/// final recorder = CameraVideoRecorder(
///   readBack: readRecordingFile,
///   discard: deleteRecordingFile,
/// );
/// ```
library;

import 'dart:io';

import 'package:tom_media_model/io.dart';

export 'package:tom_media_model/io.dart' show FileMediaByteReader;

export 'tom_media_capture_camera.dart';

/// The bytes of the recording at [path]; null when there is no such file.
Future<MediaByteReader?> readRecordingFile(String path) async =>
    FileMediaByteReader.open(path);

/// Deletes the recording at [path]; nothing when there is no such file.
Future<void> deleteRecordingFile(String path) async {
  final File file = File(path);
  if (file.existsSync()) await file.delete();
}
