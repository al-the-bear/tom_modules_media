/// The recorder's host for a program with a file system: macOS, Windows,
/// Linux, iOS and Android.
///
/// ```dart
/// final recorder = RecordAudioRecorder(host: IoRecordHost(folder: dir.path));
/// ```
library;

export 'package:tom_media_model/io.dart' show FileMediaByteReader;

export 'src/io_host.dart';
export 'tom_media_capture_record.dart';
