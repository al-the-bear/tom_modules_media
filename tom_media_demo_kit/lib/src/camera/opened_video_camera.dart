/// The seam between the camera screens and checks and the implementation
/// that opens a camera.
library;

import 'package:flutter/widgets.dart';
import 'package:tom_media_capture/tom_media_capture.dart';

/// A camera that runs: its live picture for the screen, and recordings
/// made from it.
///
/// The recording API ([MediaVideoRecorder]) starts a recording in one step
/// and has no preview; showing the picture before and while recording is
/// what an implementation adds (`tom_media_capture_camera`'s `OpenedCamera`).
/// The kit names what it needs of that here, and the host wraps its
/// implementation's camera in it, so the kit stays free of camera plugins.
abstract interface class OpenedVideoCamera {
  /// The camera that was opened.
  MediaDevice get device;

  /// Whether the camera still runs; a closed camera has no picture.
  bool get isOpen;

  /// The size of the picture as the camera delivers it, when known.
  Size? get pictureSize;

  /// The live picture, as the implementation draws it.
  Widget buildPreview();

  /// Starts recording; one recording at a time.
  Future<RecordingSession> record();

  /// Stops the camera; a recording still running is thrown away.
  Future<void> close();
}

/// Opens a camera for its preview, without recording yet. The first start
/// of a camera can take seconds: [onProgress] is told when it begins and
/// when the camera runs. Throws a [MediaException] when it cannot open.
typedef VideoCameraOpener =
    Future<OpenedVideoCamera> Function(
      VideoRecordingSettings settings, {
      MediaProgressCallback? onProgress,
    });
