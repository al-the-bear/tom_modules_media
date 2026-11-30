/// Recorders that record nothing: a test scripts what they answer.
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:tom_media_model/tom_media_model.dart';

import 'capabilities.dart';
import 'permission.dart';
import 'recorder.dart';

void _check(TomCancellationToken cancel, String operation) {
  if (cancel.isCancelled) {
    throw TomOperationCancelled(operation, cancel.reason);
  }
}

/// A session a test drives: [emitLevel] and [emitSamples] feed its streams,
/// and [stop] gives [recording].
class FakeRecordingSession implements AudioRecordingSession {
  FakeRecordingSession({required this.recording, this.canPause = true});

  /// What [stop] gives.
  final MediaRecording recording;

  final bool canPause;

  final StreamController<AudioLevel> _levels = StreamController.broadcast();
  final StreamController<AudioChunk> _samples = StreamController.broadcast();
  final Completer<RecordingEnd> _ended = Completer<RecordingEnd>();

  /// The calls made, in order: `pause`, `resume`, `stop`, `cancel`.
  final List<String> calls = [];

  @override
  RecordingState state = RecordingState.recording;

  @override
  Duration elapsed = Duration.zero;

  @override
  Stream<AudioLevel> get levels => _levels.stream;

  @override
  Stream<AudioChunk> get samples => _samples.stream;

  /// A level as the microphone would report it; [elapsed] follows it.
  void emitLevel(double dbfs, Duration at) {
    elapsed = at;
    _levels.add(AudioLevel(dbfs: dbfs, at: at));
  }

  /// A chunk of raw samples as the microphone would deliver it.
  void emitSamples(AudioChunk chunk) => _samples.add(chunk);

  /// Ends the session as the system would: [stop] then gives [recording].
  Future<void> endBySystem(RecordingEndReason reason, [String? message]) =>
      _close(RecordingEnd(reason, message));

  @override
  Future<RecordingEnd> get ended => _ended.future;

  void _mustBeOpen() {
    if (state == RecordingState.stopped) {
      throw const MediaFailed('The recording has ended.');
    }
  }

  @override
  Future<void> pause() async {
    _mustBeOpen();
    if (!canPause) {
      throw const MediaUnavailable('This recorder cannot pause.');
    }
    calls.add('pause');
    state = RecordingState.paused;
  }

  @override
  Future<void> resume() async {
    _mustBeOpen();
    calls.add('resume');
    state = RecordingState.recording;
  }

  Future<void> _close(RecordingEnd end) async {
    state = RecordingState.stopped;
    if (!_ended.isCompleted) {
      _ended.complete(end);
    }
    await _levels.close();
    await _samples.close();
  }

  @override
  Future<MediaRecording> stop() async {
    if (_ended.isCompleted && (await _ended.future).bySystem) {
      calls.add('stop');
      return recording;
    }
    _mustBeOpen();
    calls.add('stop');
    await _close(const RecordingEnd(RecordingEndReason.stopped));
    return recording;
  }

  @override
  Future<void> cancel() async {
    if (state == RecordingState.stopped) {
      return;
    }
    calls.add('cancel');
    await _close(const RecordingEnd(RecordingEndReason.cancelled));
  }
}

/// What the two fake recorders share: a scripted permission and device
/// list.
abstract class _FakeRecorder implements MediaRecorder {
  _FakeRecorder({required this.permissionState, required this.deviceList});

  /// What [permission] answers; a request turns `notDetermined` into
  /// [permissionAfterRequest].
  MediaPermissionState permissionState;

  /// What a request gives when the permission is not determined.
  MediaPermissionState permissionAfterRequest = MediaPermissionState.granted;

  List<MediaDevice> deviceList;

  /// The sessions started, the newest last.
  final List<FakeRecordingSession> sessions = [];

  bool disposed = false;

  @override
  Future<MediaPermissionState> permission({
    bool request = false,
    Duration timeout = const Duration(seconds: 60),
    TomCancellationToken cancel = TomCancellationToken.none,
  }) async {
    _check(cancel, 'permission');
    if (request && permissionState == MediaPermissionState.notDetermined) {
      permissionState = permissionAfterRequest;
    }
    return permissionState;
  }

  @override
  Future<List<MediaDevice>> devices({
    TomCancellationToken cancel = TomCancellationToken.none,
  }) async {
    _check(cancel, 'devices');
    return List.unmodifiable(deviceList);
  }

  void _mayStart(MediaCapability capability, MediaDevice? device) {
    capability.ensure();
    if (!permissionState.allowsRecording) {
      throw const MediaPermissionRefused('Recording is not allowed.');
    }
    if (deviceList.isEmpty ||
        (device != null && !deviceList.contains(device))) {
      throw MediaNoDevice(
        device == null ? 'There is no device.' : 'No device "${device.label}".',
      );
    }
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    for (final FakeRecordingSession session in sessions) {
      await session.cancel();
    }
  }
}

/// An audio recorder for tests.
class FakeAudioRecorder extends _FakeRecorder implements MediaAudioRecorder {
  FakeAudioRecorder({
    this.capability = const AudioRecorderCapabilities.available(
      formats: [AudioFileFormat.aacLc, AudioFileFormat.wav],
    ),
    super.permissionState = MediaPermissionState.granted,
    List<MediaDevice>? devices,
  }) : super(deviceList: devices ?? [defaultMicrophone]);

  /// The one microphone a fake has unless a test gives others.
  static const MediaDevice defaultMicrophone = MediaDevice(
    id: 'fake-microphone',
    label: 'Fake microphone',
    kind: MediaDeviceKind.microphone,
  );

  /// What [capabilities] answers.
  AudioRecorderCapabilities capability;

  /// The settings of every [start], in order.
  final List<AudioRecordingSettings> started = [];

  @override
  Future<AudioRecorderCapabilities> capabilities({
    TomCancellationToken cancel = TomCancellationToken.none,
  }) async {
    _check(cancel, 'capabilities');
    return capability;
  }

  @override
  Future<AudioRecordingSession> start(
    AudioRecordingSettings settings, {
    TomCancellationToken cancel = TomCancellationToken.none,
  }) async {
    _check(cancel, 'start');
    _mayStart(capability, settings.device);
    if (!capability.formats.contains(settings.format)) {
      throw MediaUnsupported(
        '${settings.format.name} cannot be recorded here.',
      );
    }
    started.add(settings);
    final FakeRecordingSession session = FakeRecordingSession(
      canPause: capability.pause,
      recording: MediaRecording(
        source: MediaSource.bytes(
          Uint8List(0),
          name: 'recording.${settings.format.extension}',
          mimeType: settings.format.mimeType,
        ),
        duration: Duration.zero,
        mimeType: settings.format.mimeType,
        sampleRate: settings.sampleRate,
        channels: settings.channels,
      ),
    );
    sessions.add(session);
    return session;
  }
}

/// A video recorder for tests.
class FakeVideoRecorder extends _FakeRecorder implements MediaVideoRecorder {
  FakeVideoRecorder({
    this.capability = const VideoRecorderCapabilities.available(
      mimeType: 'video/mp4',
    ),
    super.permissionState = MediaPermissionState.granted,
    List<MediaDevice>? devices,
  }) : super(deviceList: devices ?? [defaultCamera]);

  /// The one camera a fake has unless a test gives others.
  static const MediaDevice defaultCamera = MediaDevice(
    id: 'fake-camera',
    label: 'Fake camera',
    kind: MediaDeviceKind.camera,
  );

  /// What [capabilities] answers.
  VideoRecorderCapabilities capability;

  /// The settings of every [start], in order.
  final List<VideoRecordingSettings> started = [];

  @override
  Future<VideoRecorderCapabilities> capabilities({
    TomCancellationToken cancel = TomCancellationToken.none,
  }) async {
    _check(cancel, 'capabilities');
    return capability;
  }

  @override
  Future<RecordingSession> start(
    VideoRecordingSettings settings, {
    MediaProgressCallback? onProgress,
    TomCancellationToken cancel = TomCancellationToken.none,
  }) async {
    _check(cancel, 'start');
    _mayStart(capability, settings.camera);
    onProgress?.call(
      const MediaProgress(done: Duration.zero, note: 'opening the camera'),
    );
    started.add(settings);
    final String mimeType = capability.mimeType ?? 'video/mp4';
    final FakeRecordingSession session = FakeRecordingSession(
      canPause: capability.pause,
      recording: MediaRecording(
        source: MediaSource.bytes(
          Uint8List(0),
          name: 'recording.${mimeType.split('/').last}',
          mimeType: mimeType,
        ),
        duration: Duration.zero,
        mimeType: mimeType,
        width: settings.width,
        height: settings.height,
        channels: settings.withAudio ? 1 : null,
      ),
    );
    sessions.add(session);
    return session;
  }
}
