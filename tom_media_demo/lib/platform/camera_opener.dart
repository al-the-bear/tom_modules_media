import 'package:flutter/widgets.dart' show Size, Widget;
import 'package:tom_media_capture_camera/tom_media_capture_camera.dart';
import 'package:tom_media_demo_kit/camera.dart';

/// Opens `tom_media_capture_camera`'s camera for the kit's camera screens:
/// its opened camera, with the live picture, wrapped in the kit's seam.
VideoCameraOpener openerOf(CameraVideoRecorder recorder) =>
    (
      VideoRecordingSettings settings, {
      MediaProgressCallback? onProgress,
    }) async =>
        _OpenedCamera(await recorder.open(settings, onProgress: onProgress));

final class _OpenedCamera implements OpenedVideoCamera {
  _OpenedCamera(this._camera);

  final OpenedCamera _camera;

  @override
  MediaDevice get device => _camera.device;

  @override
  bool get isOpen => _camera.isOpen;

  @override
  Size? get pictureSize => _camera.pictureSize;

  @override
  Widget buildPreview() => _camera.buildPreview();

  @override
  Future<RecordingSession> record() => _camera.record();

  @override
  Future<void> close() => _camera.close();
}
