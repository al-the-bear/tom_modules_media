/// The calls the recorder makes into `camera`, behind an interface so a test
/// can stand in for the platform.
library;

import 'package:camera/camera.dart';
import 'package:flutter/widgets.dart';

/// What [CameraVideoRecorder] asks of the `camera` plugin.
abstract interface class CameraBackend {
  /// The cameras there are.
  Future<List<CameraDescription>> availableCameras();

  /// A camera to open, at [preset], with sound or without.
  CameraDriver create(
    CameraDescription camera,
    ResolutionPreset preset, {
    required bool enableAudio,
    int? fps,
  });
}

/// One camera: what `camera`'s `CameraController` does for the recorder.
abstract interface class CameraDriver implements Listenable {
  /// Opens the camera; the first time on a machine this may take seconds.
  Future<void> initialize();

  bool get isInitialized;

  /// The size of the picture, as the camera delivers it.
  Size? get previewSize;

  /// The camera's last error, while there is one.
  String? get errorDescription;

  Future<void> startVideoRecording();
  Future<void> pauseVideoRecording();
  Future<void> resumeVideoRecording();

  /// Ends the recording; gives its file (a blob URL in the browser).
  Future<String> stopVideoRecording();

  /// The live picture.
  Widget buildPreview();

  Future<void> dispose();
}

/// The [CameraBackend] of the real platform.
final class PluginCameraBackend implements CameraBackend {
  const PluginCameraBackend();

  @override
  Future<List<CameraDescription>> availableCameras() =>
      // The plugin's top-level function, named apart from this method.
      _availableCameras();

  @override
  CameraDriver create(
    CameraDescription camera,
    ResolutionPreset preset, {
    required bool enableAudio,
    int? fps,
  }) => _ControllerDriver(
    CameraController(camera, preset, enableAudio: enableAudio, fps: fps),
  );
}

Future<List<CameraDescription>> _availableCameras() => availableCameras();

final class _ControllerDriver implements CameraDriver {
  _ControllerDriver(this._controller);

  final CameraController _controller;

  @override
  void addListener(VoidCallback listener) => _controller.addListener(listener);

  @override
  void removeListener(VoidCallback listener) =>
      _controller.removeListener(listener);

  @override
  Future<void> initialize() => _controller.initialize();

  @override
  bool get isInitialized => _controller.value.isInitialized;

  @override
  Size? get previewSize => _controller.value.previewSize;

  @override
  String? get errorDescription => _controller.value.errorDescription;

  @override
  Future<void> startVideoRecording() => _controller.startVideoRecording();

  @override
  Future<void> pauseVideoRecording() => _controller.pauseVideoRecording();

  @override
  Future<void> resumeVideoRecording() => _controller.resumeVideoRecording();

  @override
  Future<String> stopVideoRecording() async =>
      (await _controller.stopVideoRecording()).path;

  @override
  Widget buildPreview() => CameraPreview(_controller);

  @override
  Future<void> dispose() => _controller.dispose();
}
