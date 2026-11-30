/// Video recording with sound over the `camera` plugin, with
/// `camera_desktop` on macOS, Windows and Linux: [CameraVideoRecorder]
/// implements `tom_media_capture`'s `MediaVideoRecorder`, and
/// [MediaCameraPreview] shows the camera's picture.
///
/// Reading a recording's header back and deleting a recording thrown away
/// differ per platform: `io.dart` has both for a file system, `web.dart`
/// releases a browser's blob. This entry point holds what is the same on
/// every platform.
library;

export 'package:tom_media_capture/tom_media_capture.dart';

export 'src/backend.dart';
export 'src/platform.dart';
export 'src/preview.dart';
export 'src/recorder.dart';
