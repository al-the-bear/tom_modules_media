import 'package:tom_media_capture_camera/web.dart';

/// Releases the blob of a recording thrown away.
CameraVideoRecorder createVideoRecorder() =>
    CameraVideoRecorder(discard: releaseRecordingUrl);
