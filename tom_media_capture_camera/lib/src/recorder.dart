/// The video recorder over `camera` and `camera_desktop`.
library;

import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/widgets.dart';
import 'package:tom_media_capture/tom_media_capture.dart';

import 'backend.dart';
import 'platform.dart';
import 'within.dart';

/// Opens the bytes of a recording at a path, or in the browser a blob URL,
/// to read its header back; `io.dart` has the one for files.
typedef MediaReadBack = Future<MediaByteReader?> Function(String location);

/// Deletes a recording thrown away; `io.dart` deletes the file, `web.dart`
/// releases the blob.
typedef MediaDiscard = Future<void> Function(String location);

/// The `camera` preset nearest to a size asked for in pixels. A preset is
/// not a size (the same preset is 1280×720 on one platform and 1920×1080 on
/// another), so the recording says the size it has.
ResolutionPreset presetFor(int width, int height) {
  final int shorter = width < height ? width : height;
  if (shorter <= 288) return ResolutionPreset.low;
  if (shorter <= 480) return ResolutionPreset.medium;
  if (shorter <= 720) return ResolutionPreset.high;
  if (shorter <= 1080) return ResolutionPreset.veryHigh;
  if (shorter <= 2160) return ResolutionPreset.ultraHigh;
  return ResolutionPreset.max;
}

/// Records video with sound through `camera` on iOS, Android and the web,
/// and through `camera_desktop` behind the same API on macOS, Windows and
/// Linux.
///
/// - **Sizes are named in pixels** ([VideoRecordingSettings.width] and
///   `height`) and mapped to the nearest preset; the recording says the
///   size it has.
/// - **The first start of a camera can take seconds** (six on a Mac the
///   first time): [open] and [start] report it to `onProgress`, and
///   [MediaCameraPreview] shows a waiting state until the camera runs.
/// - **The recording** is an MP4 file with H.264 and AAC; in the browser a
///   WebM blob (VP9 and Opus), handed back as a `blob:` URL.
/// - **A microphone cannot be chosen**: the camera plugins record from the
///   system's default one. **Pausing** is not possible on the desktops.
/// - Only video is recorded here; sound alone is `tom_media_capture_record`,
///   so an application that records sound alone has no camera plugin.
final class CameraVideoRecorder implements MediaVideoRecorder {
  CameraVideoRecorder({
    CameraBackend backend = const PluginCameraBackend(),
    MediaReadBack? readBack,
    MediaDiscard? discard,
    VideoRecorderPlatform? platform,
    this.openTimeout = const Duration(seconds: 60),
  }) : _backend = backend,
       _readBack = readBack,
       _discard = discard,
       _platform = platform ?? VideoRecorderPlatform.current;

  final CameraBackend _backend;
  final MediaReadBack? _readBack;
  final MediaDiscard? _discard;
  final VideoRecorderPlatform? _platform;

  /// How long a camera may take to open, its permission dialog included.
  final Duration openTimeout;

  MediaPermissionState? _learned;
  final Set<OpenedCamera> _open = {};
  bool _disposed = false;

  void _check(TomCancellationToken cancel, String operation) {
    if (cancel.isCancelled) {
      throw TomOperationCancelled(operation, cancel.reason);
    }
    if (_disposed) {
      throw const MediaFailed('The recorder has been disposed.');
    }
  }

  Future<List<CameraDescription>> _cameras() async {
    try {
      return await _backend.availableCameras();
    } on Object catch (error) {
      throw _mapError(error, 'The cameras could not be listed.');
    }
  }

  @override
  Future<MediaPermissionState> permission({
    bool request = false,
    Duration timeout = const Duration(seconds: 60),
    TomCancellationToken cancel = TomCancellationToken.none,
  }) async {
    _check(cancel, 'permission');
    final VideoRecorderPlatform? platform = _platform;
    if (platform == null || !platform.asksPermission) {
      return MediaPermissionState.notApplicable;
    }
    final MediaPermissionState? learned = _learned;
    // The camera plugins have no question for the permission: it is learned
    // by opening a camera, which asks.
    if (learned == MediaPermissionState.granted ||
        learned == MediaPermissionState.permanentlyDenied ||
        !request) {
      return learned ?? MediaPermissionState.notDetermined;
    }
    final List<CameraDescription> cameras = await _cameras();
    if (cameras.isEmpty) return MediaPermissionState.notDetermined;
    final CameraDriver driver = _backend.create(
      cameras.first,
      ResolutionPreset.low,
      enableAudio: true,
    );
    final Future<Object?> opening = driver.initialize().then<Object?>(
      (_) => true,
      onError: (Object error) => error,
    );
    final Object? outcome = await within(
      opening.then((o) => o!),
      timeout,
      cancel,
    );
    // Closed once it has finished opening, however that ends.
    unawaited(opening.whenComplete(driver.dispose));
    _check(cancel, 'permission');
    if (outcome == null) return MediaPermissionState.notDetermined;
    if (outcome == true) return _learned = MediaPermissionState.granted;
    final MediaPermissionState? refused = _refusalOf(outcome);
    if (refused != null) return _learned = refused;
    throw _mapError(outcome, 'The camera did not open.');
  }

  @override
  Future<List<MediaDevice>> devices({
    TomCancellationToken cancel = TomCancellationToken.none,
  }) async {
    _check(cancel, 'devices');
    return [for (final CameraDescription c in await _cameras()) _deviceOf(c)];
  }

  @override
  Future<VideoRecorderCapabilities> capabilities({
    TomCancellationToken cancel = TomCancellationToken.none,
  }) async {
    _check(cancel, 'capabilities');
    final VideoRecorderPlatform? platform = _platform;
    if (platform == null) {
      return const VideoRecorderCapabilities.unavailable(
        'Recording video is not supported on this platform.',
      );
    }
    final List<String> requirements = [
      if (platform == VideoRecorderPlatform.linux)
        'GStreamer 1.0 with its base and good plug-ins, for the camera',
    ];
    final List<CameraDescription> cameras;
    try {
      cameras = await _cameras();
    } on MediaException catch (error) {
      return VideoRecorderCapabilities.unavailable(
        error.detail == null
            ? error.message
            : '${error.message} ${error.detail}',
        code: error.code,
        requirements: requirements,
      );
    }
    if (cameras.isEmpty) {
      return VideoRecorderCapabilities.unavailable(
        'There is no camera.',
        code: MediaErrorCode.noDevice,
        requirements: requirements,
      );
    }
    return VideoRecorderCapabilities.available(
      mimeType: platform.mimeType,
      pause: platform.canPause,
      requirements: requirements,
    );
  }

  /// Opens a camera for its preview, without recording yet; [record] on it
  /// starts a recording. The first start of a camera can take seconds:
  /// [onProgress] is told when it begins and when the camera runs.
  Future<OpenedCamera> open(
    VideoRecordingSettings settings, {
    MediaProgressCallback? onProgress,
    TomCancellationToken cancel = TomCancellationToken.none,
  }) async {
    _check(cancel, 'open');
    final VideoRecorderCapabilities can = await capabilities(cancel: cancel);
    can.ensure();
    if (settings.microphone != null) {
      throw const MediaUnsupported(
        'A microphone cannot be chosen for a video: the camera plugins '
        'record from the system\'s default microphone.',
      );
    }
    final List<CameraDescription> cameras = await _cameras();
    final MediaDevice? wanted = settings.camera;
    final CameraDescription? camera = wanted == null
        ? cameras.firstOrNull
        : cameras.where((c) => c.name == wanted.id).firstOrNull;
    if (camera == null) {
      throw MediaNoDevice(
        wanted == null
            ? 'There is no camera.'
            : 'The camera "${wanted.label}" is not there.',
      );
    }
    final CameraDriver driver = _backend.create(
      camera,
      presetFor(settings.width, settings.height),
      enableAudio: settings.withAudio,
      fps: settings.frameRate?.round(),
    );
    final Stopwatch clock = Stopwatch()..start();
    onProgress?.call(
      const MediaProgress(done: Duration.zero, note: 'Starting the camera'),
    );
    final Future<Object?> opening = driver.initialize().then<Object?>(
      (_) => true,
      onError: (Object error) => error,
    );
    final Object? outcome = await within(
      opening.then((o) => o!),
      openTimeout,
      cancel,
    );
    if (outcome != true) {
      unawaited(opening.whenComplete(driver.dispose));
      _check(cancel, 'open');
      if (outcome == null) {
        throw MediaFailed(
          'The camera did not start within ${openTimeout.inSeconds} s.',
        );
      }
      final MediaPermissionState? refused = _refusalOf(outcome);
      if (refused != null) _learned = refused;
      throw _mapError(outcome, 'The camera did not start.');
    }
    if (_platform!.asksPermission) _learned = MediaPermissionState.granted;
    onProgress?.call(
      MediaProgress(done: clock.elapsed, note: 'The camera is running'),
    );
    final OpenedCamera opened = OpenedCamera._(
      this,
      driver,
      _deviceOf(camera),
      settings,
    );
    _open.add(opened);
    return opened;
  }

  @override
  Future<CameraRecordingSession> start(
    VideoRecordingSettings settings, {
    MediaProgressCallback? onProgress,
    TomCancellationToken cancel = TomCancellationToken.none,
  }) async {
    final OpenedCamera camera = await open(
      settings,
      onProgress: onProgress,
      cancel: cancel,
    );
    try {
      return await camera._record(closeAtEnd: true);
    } on Object {
      await camera.close();
      rethrow;
    }
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    for (final OpenedCamera camera in List.of(_open)) {
      await camera.close();
    }
    _disposed = true;
  }
}

/// A camera that runs: its preview is on screen ([MediaCameraPreview]),
/// and [record] records from it.
final class OpenedCamera {
  OpenedCamera._(this._recorder, this._driver, this.device, this.settings);

  final CameraVideoRecorder _recorder;
  final CameraDriver _driver;

  /// The camera that was opened.
  final MediaDevice device;

  /// What was asked for.
  final VideoRecordingSettings settings;

  CameraRecordingSession? _session;
  bool _closed = false;

  /// Whether the camera still runs.
  bool get isOpen => !_closed;

  /// The size of the picture as the camera delivers it.
  Size? get pictureSize => _driver.previewSize;

  /// The live picture; [MediaCameraPreview] wraps it with a waiting state.
  Widget buildPreview() => _driver.buildPreview();

  /// Starts recording; one recording at a time.
  Future<CameraRecordingSession> record() => _record(closeAtEnd: false);

  Future<CameraRecordingSession> _record({required bool closeAtEnd}) async {
    if (_closed) throw const MediaFailed('The camera has been closed.');
    if (_session != null) {
      throw const MediaFailed('This camera is already recording.');
    }
    try {
      await _driver.startVideoRecording();
    } on Object catch (error) {
      throw _mapError(error, 'The recording did not start.');
    }
    final CameraRecordingSession session = CameraRecordingSession._(
      this,
      closeAtEnd: closeAtEnd,
    );
    _session = session;
    return session;
  }

  /// Stops the camera; a recording still running is thrown away.
  Future<void> close() async {
    if (_closed) return;
    await _session?.cancel();
    _closed = true;
    _recorder._open.remove(this);
    await _driver.dispose();
  }
}

/// A video being recorded.
final class CameraRecordingSession implements RecordingSession {
  CameraRecordingSession._(this.camera, {required bool closeAtEnd})
    : _closeAtEnd = closeAtEnd {
    _clock.start();
    camera._driver.addListener(_onChange);
  }

  /// The camera recorded from; its preview stays on screen while recording.
  final OpenedCamera camera;
  final bool _closeAtEnd;

  final Stopwatch _clock = Stopwatch();
  final StreamController<AudioLevel> _levels = StreamController.broadcast();
  final Completer<RecordingEnd> _ended = Completer<RecordingEnd>();
  Future<MediaRecording?>? _kept;
  bool _ending = false;

  CameraDriver get _driver => camera._driver;
  VideoRecorderPlatform get _platform => camera._recorder._platform!;

  @override
  RecordingState state = RecordingState.recording;

  @override
  Duration get elapsed => _clock.elapsed;

  /// The camera plugins report no level: the stream stays empty and ends
  /// with the session.
  @override
  Stream<AudioLevel> get levels => _levels.stream;

  @override
  Future<RecordingEnd> get ended => _ended.future;

  void _onChange() {
    final String? error = _driver.errorDescription;
    if (error == null || _ending || _ended.isCompleted) return;
    // The camera failed while recording: keep what can be kept.
    _ending = true;
    final Future<MediaRecording?> kept = _keep();
    _kept = kept;
    unawaited(kept.then((_) => _finish(_endOf(error))));
  }

  Future<MediaRecording?> _keep() async {
    try {
      return await _describe(await _driver.stopVideoRecording());
    } on Object {
      return null;
    }
  }

  void _mustBeRunning() {
    if (state == RecordingState.stopped) {
      throw const MediaFailed('The recording has ended.');
    }
  }

  @override
  Future<void> pause() async {
    _mustBeRunning();
    if (!_platform.canPause) {
      throw const MediaUnavailable(
        'A video cannot be paused on this platform.',
      );
    }
    try {
      await _driver.pauseVideoRecording();
    } on Object catch (error) {
      throw _mapError(error, 'The recording could not be paused.');
    }
    state = RecordingState.paused;
    _clock.stop();
  }

  @override
  Future<void> resume() async {
    _mustBeRunning();
    try {
      await _driver.resumeVideoRecording();
    } on Object catch (error) {
      throw _mapError(error, 'The recording could not go on.');
    }
    state = RecordingState.recording;
    _clock.start();
  }

  @override
  Future<MediaRecording> stop() async {
    final Future<MediaRecording?>? kept = _kept;
    if (kept != null) {
      final MediaRecording? recording = await kept;
      if (recording == null) {
        throw MediaFailed(
          'Nothing was kept of the recording: ${await _ended.future}.',
        );
      }
      return recording;
    }
    _mustBeRunning();
    _ending = true;
    try {
      final String location = await _driver.stopVideoRecording();
      return await _describe(location);
    } on Object catch (error) {
      throw _mapError(error, 'The recording could not be stopped.');
    } finally {
      await _finish(const RecordingEnd(RecordingEndReason.stopped));
    }
  }

  @override
  Future<void> cancel() async {
    if (state == RecordingState.stopped) return;
    _ending = true;
    try {
      final String location = await _driver.stopVideoRecording();
      await camera._recorder._discard?.call(location);
    } on Object {
      // Thrown away whatever the platform says.
    }
    await _finish(const RecordingEnd(RecordingEndReason.cancelled));
  }

  Future<MediaRecording> _describe(String location) async {
    final bool isUrl =
        location.startsWith('blob:') || location.startsWith('http');
    final MediaByteReader? reader = await camera._recorder._readBack?.call(
      location,
    );
    final MediaHeaderFacts? facts = reader == null
        ? null
        : await readMediaHeader(reader);
    // A WebM header is not read: the browser's recording is WebM with a
    // picture by its nature.
    final String mimeType = facts?.container == MediaContainer.mp4
        ? facts!.mimeType
        : _platform.mimeType;
    final Size? size = _driver.previewSize;
    final bool hasSound = camera.settings.withAudio;
    return MediaRecording(
      source: isUrl
          ? MediaSource.url(Uri.parse(location), mimeType: mimeType)
          : MediaSource.file(location),
      duration: facts?.duration ?? elapsed,
      mimeType: mimeType,
      sizeBytes: reader?.length,
      width: facts?.width ?? size?.width.round(),
      height: facts?.height ?? size?.height.round(),
      sampleRate: hasSound ? facts?.sampleRate : null,
      channels: hasSound ? facts?.channels : null,
    );
  }

  Future<void> _finish(RecordingEnd end) async {
    if (_ended.isCompleted) return;
    state = RecordingState.stopped;
    _clock.stop();
    _driver.removeListener(_onChange);
    camera._session = null;
    _ended.complete(end);
    await _levels.close();
    if (_closeAtEnd) await camera.close();
  }
}

MediaDevice _deviceOf(CameraDescription camera) {
  final bool named = int.tryParse(camera.name) == null;
  final String side = switch (camera.lensDirection) {
    CameraLensDirection.front => 'Front camera',
    CameraLensDirection.back => 'Back camera',
    CameraLensDirection.external => 'External camera',
  };
  // camera_desktop appends the platform's identifier in brackets: a UUID
  // on macOS ("FaceTime HD Camera (47B4B64B-…)"), a device path on Windows
  // ("Integrated Camera (\\?\usb#vid_04f2…)"). The label leaves it out.
  final String label = camera.name.replaceFirst(
    RegExp(r'\s*\([^()\s]{8,}\)$'),
    '',
  );
  return MediaDevice(
    id: camera.name,
    label: named ? label : side,
    kind: MediaDeviceKind.camera,
  );
}

String _codeOf(Object error) => switch (error) {
  CameraException(:final String code) => code,
  _ => '',
};

String _detailOf(Object error) => switch (error) {
  CameraException(:final String code, :final String? description) =>
    description == null ? code : '$code: $description',
  _ => '$error',
};

/// The permission state a refusal to open says, or null when the error is
/// no refusal.
MediaPermissionState? _refusalOf(Object error) {
  final String code = _codeOf(error);
  if (code.endsWith('WithoutPrompt') || code.endsWith('Restricted')) {
    return MediaPermissionState.permanentlyDenied;
  }
  if (code.endsWith('AccessDenied') ||
      _detailOf(error).toLowerCase().contains('permission')) {
    return MediaPermissionState.denied;
  }
  return null;
}

MediaException _mapError(Object error, String what) {
  if (error is MediaException) return error;
  final String detail = _detailOf(error);
  final String lower = detail.toLowerCase();
  if (_refusalOf(error) != null) {
    return MediaPermissionRefused(
      '$what The camera or microphone permission was refused.',
      detail: detail,
    );
  }
  if (lower.contains('notfound') || lower.contains('no camera')) {
    return MediaNoDevice('$what There is no camera.', detail: detail);
  }
  if (lower.contains('gstreamer') || lower.contains('plugin')) {
    return MediaUnavailable(
      '$what It needs GStreamer and its plug-ins.',
      detail: detail,
    );
  }
  return MediaFailed(what, detail: detail);
}

RecordingEnd _endOf(String error) {
  final String lower = error.toLowerCase();
  if (lower.contains('disconnect') ||
      lower.contains('unplug') ||
      lower.contains('removed')) {
    return RecordingEnd(RecordingEndReason.deviceLost, error);
  }
  if (lower.contains('interrupt')) {
    return RecordingEnd(RecordingEndReason.interrupted, error);
  }
  if (lower.contains('permission') || lower.contains('denied')) {
    return RecordingEnd(RecordingEndReason.permissionRevoked, error);
  }
  return RecordingEnd(RecordingEndReason.failed, error);
}
