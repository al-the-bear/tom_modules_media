/// Recording video: the panel (the camera to choose, its preview, the
/// record button) and the check that records a moment of video with the
/// preview running and verifies what was recorded.
///
/// Both take the API's `MediaVideoRecorder` and a [VideoCameraOpener] that
/// opens a camera as an [OpenedVideoCamera]: the recording API has no
/// preview, so the host wraps its implementation's camera (for example
/// `tom_media_capture_camera`'s `OpenedCamera`) in that interface.
library;

export 'src/camera/camera_check.dart';
export 'src/camera/camera_recorder_panel.dart';
export 'src/camera/opened_video_camera.dart';
export 'src/camera/video_camera_preview.dart';
