/// A camera's live picture, with a waiting state while it starts.
library;

import 'package:material_ui/material_ui.dart';

import 'opened_video_camera.dart';

/// Shows [camera]'s live picture, and while there is no camera yet (it is
/// being opened, which can take seconds the first time) a waiting state:
/// [waiting], or a progress indicator with [waitingLabel].
///
/// Without the waiting state a screen stays blank for the seconds a camera
/// takes to start, which reads as broken.
class VideoCameraPreview extends StatelessWidget {
  const VideoCameraPreview({
    super.key,
    required this.camera,
    this.waiting,
    this.waitingLabel = 'Starting the camera…',
  });

  /// The camera; null while it is being opened.
  final OpenedVideoCamera? camera;

  /// What is shown while there is no camera; a progress indicator with
  /// [waitingLabel] when null.
  final Widget? waiting;

  /// The words under the progress indicator.
  final String waitingLabel;

  @override
  Widget build(BuildContext context) {
    final OpenedVideoCamera? opened = camera;
    if (opened != null && opened.isOpen) return opened.buildPreview();
    return waiting ??
        Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 12),
              Text(waitingLabel, textAlign: TextAlign.center),
            ],
          ),
        );
  }
}
