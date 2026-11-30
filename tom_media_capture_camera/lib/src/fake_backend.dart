/// A stand-in for the camera plugins.
library;

import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/widgets.dart';

import 'backend.dart';

/// A [CameraBackend] a test scripts: the cameras there are, and how each
/// [FakeCameraDriver] it creates behaves.
final class FakeCameraBackend implements CameraBackend {
  FakeCameraBackend({List<CameraDescription>? cameras})
    : cameras = cameras ?? [defaultCamera];

  /// The one camera a fake has unless a test gives others.
  static const CameraDescription defaultCamera = CameraDescription(
    name: 'FaceTime HD Camera',
    lensDirection: CameraLensDirection.external,
    sensorOrientation: 0,
  );

  List<CameraDescription> cameras;

  /// What listing the cameras throws instead, once.
  Object? listError;

  /// What opening the next camera throws instead of opening, once.
  Object? openError;

  /// Set: the next camera opens only when this completes.
  Completer<void>? openGate;

  /// The size the cameras deliver.
  Size pictureSize = const Size(1280, 720);

  /// What a stopped recording is: a path or a blob URL.
  String recordingLocation = 'memory/video.mp4';

  /// Every camera created, the newest last, with its preset.
  final List<FakeCameraDriver> drivers = [];

  @override
  Future<List<CameraDescription>> availableCameras() async {
    final Object? error = listError;
    if (error != null) {
      listError = null;
      throw error;
    }
    return List.of(cameras);
  }

  @override
  CameraDriver create(
    CameraDescription camera,
    ResolutionPreset preset, {
    required bool enableAudio,
    int? fps,
  }) {
    final FakeCameraDriver driver = FakeCameraDriver._(
      this,
      camera,
      preset,
      enableAudio,
      fps,
      openError,
      openGate,
    );
    openError = null;
    openGate = null;
    drivers.add(driver);
    return driver;
  }
}

/// One camera of a [FakeCameraBackend].
final class FakeCameraDriver extends ChangeNotifier implements CameraDriver {
  FakeCameraDriver._(
    this._backend,
    this.camera,
    this.preset,
    this.enableAudio,
    this.fps,
    this._openError,
    this._gate,
  );

  final FakeCameraBackend _backend;
  final CameraDescription camera;
  final ResolutionPreset preset;
  final bool enableAudio;
  final int? fps;
  final Object? _openError;
  final Completer<void>? _gate;

  /// Every call, in order: `initialize`, `start`, `pause`, `resume`,
  /// `stop`, `dispose`.
  final List<String> calls = [];

  bool _initialized = false;
  bool _recording = false;
  String? _error;

  @override
  Future<void> initialize() async {
    calls.add('initialize');
    await _gate?.future;
    final Object? error = _openError;
    if (error != null) throw error;
    _initialized = true;
  }

  @override
  bool get isInitialized => _initialized;

  @override
  Size? get previewSize => _initialized ? _backend.pictureSize : null;

  @override
  String? get errorDescription => _error;

  /// The camera failing as the platform reports it (unplugged, taken).
  void fail(String description) {
    _error = description;
    notifyListeners();
  }

  @override
  Future<void> startVideoRecording() async {
    calls.add('start');
    _recording = true;
  }

  @override
  Future<void> pauseVideoRecording() async => calls.add('pause');

  @override
  Future<void> resumeVideoRecording() async => calls.add('resume');

  @override
  Future<String> stopVideoRecording() async {
    calls.add('stop');
    if (!_recording) {
      throw CameraException('videoRecordingFailed', 'Not recording.');
    }
    _recording = false;
    return _backend.recordingLocation;
  }

  @override
  Widget buildPreview() => const SizedBox(key: ValueKey('fake-camera-preview'));

  @override
  Future<void> dispose() async {
    calls.add('dispose');
    super.dispose();
  }
}
