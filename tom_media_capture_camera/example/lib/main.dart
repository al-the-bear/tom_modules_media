/// Records video with `tom_media_capture_camera`.
///
/// `flutter run` shows the kit's camera panel: the camera's preview (a
/// waiting state while it starts), the camera to choose and the record
/// button. With `--dart-define=CHECK=true` it records three seconds
/// instead, with the preview on screen, and prints the result as one line,
/// `CAMERA_CHECK {json}`.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:tom_media_capture_camera/tom_media_capture_camera.dart';
import 'package:tom_media_demo_kit/camera.dart';

import 'recorder.dart';
import 'package:tom_media_demo_kit/tom_media_demo_kit.dart' show demoCheckLines;

const bool _checkMode = bool.fromEnvironment('CHECK');

/// The check's result once it has run.
final Completer<CameraCheck> cameraCheck = Completer();

void main() => runApp(const CameraExampleApp(check: _checkMode));

class CameraExampleApp extends StatefulWidget {
  const CameraExampleApp({super.key, this.check = false});

  /// Records three seconds by itself and reports to [cameraCheck].
  final bool check;

  @override
  State<CameraExampleApp> createState() => _CameraExampleAppState();
}

class _CameraExampleAppState extends State<CameraExampleApp> {
  final CameraVideoRecorder _recorder = createVideoRecorder();

  void _reported(CameraCheck check) {
    // The failures on a line short enough for a log that cuts long lines.
    demoCheckLines('CAMERA_CHECK', check).forEach(debugPrint);
    if (!cameraCheck.isCompleted) cameraCheck.complete(check);
  }

  @override
  void dispose() {
    unawaited(_recorder.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Recording video',
    theme: ThemeData(colorSchemeSeed: Colors.indigo),
    home: Scaffold(
      appBar: AppBar(title: const Text('Recording video')),
      body: CameraRecorderPanel(
        recorder: _recorder,
        open: openerOf(_recorder),
        check: widget.check,
        onCheck: _reported,
      ),
    ),
  );
}

/// Opens cameras of [recorder] as the kit's [OpenedVideoCamera].
VideoCameraOpener openerOf(CameraVideoRecorder recorder) =>
    (settings, {onProgress}) async =>
        _OpenedCamera(await recorder.open(settings, onProgress: onProgress));

/// `tom_media_capture_camera`'s camera as the kit takes it.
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
