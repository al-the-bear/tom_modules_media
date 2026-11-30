import 'package:tom_media_capture_camera/io.dart';

/// Reads a recording's header back from its file; deletes one thrown away.
CameraVideoRecorder createVideoRecorder() => CameraVideoRecorder(
  readBack: readRecordingFile,
  discard: deleteRecordingFile,
);
