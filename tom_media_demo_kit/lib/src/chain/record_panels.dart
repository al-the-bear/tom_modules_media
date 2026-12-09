/// The two ways the chain's screen records a source: sound alone with a
/// microphone, or a video with a camera. Each panel hands the recording on
/// when it is stopped; the recorders come from the host.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:tom_media_capture/tom_media_capture.dart';
import 'package:tom_media_ui/tom_media_ui.dart';

import 'platform.dart';

import '../camera/opened_video_camera.dart';
import '../camera/video_camera_preview.dart';

/// Records sound from a microphone the user picks, with its level on
/// screen; AAC where the platform records it, what a phone's recording is.
class SoundRecordPanel extends StatefulWidget {
  const SoundRecordPanel({
    required this.createRecorder,
    required this.onRecorded,
    super.key,
  });

  /// Makes the recorder when the panel is shown; the panel disposes it.
  /// [ChainPlatform.createAudioRecorder] in the chain's screen.
  final Future<MediaAudioRecorder> Function() createRecorder;

  /// Told each recording when it is stopped.
  final void Function(MediaRecording recording) onRecorded;

  @override
  State<SoundRecordPanel> createState() => _SoundRecordPanelState();
}

class _SoundRecordPanelState extends State<SoundRecordPanel> {
  MediaAudioRecorder? _recorder;
  AudioRecorderCapabilities? _can;
  List<MediaDevice> _devices = [];
  MediaDevice? _device;
  AudioRecordingSession? _session;
  MediaRecordButtonState _state = MediaRecordButtonState.starting;
  AudioLevel? _level;
  Timer? _tick;
  String _message = '';
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final MediaAudioRecorder recorder = await widget.createRecorder();
    if (_disposed) {
      await recorder.dispose();
      return;
    }
    _recorder = recorder;
    await recorder.permission(request: true);
    final AudioRecorderCapabilities can = await recorder.capabilities();
    final List<MediaDevice> devices = can.available
        ? await recorder.devices()
        : const [];
    if (!mounted) return;
    setState(() {
      _can = can;
      _devices = devices;
      _state = can.available
          ? MediaRecordButtonState.idle
          : MediaRecordButtonState.unavailable;
    });
  }

  Future<void> _record() async {
    setState(() => _state = MediaRecordButtonState.starting);
    try {
      final List<AudioFileFormat> formats = _can!.formats;
      final AudioRecordingSession session = await _recorder!.start(
        AudioRecordingSettings(
          format: formats.contains(AudioFileFormat.aacLc)
              ? AudioFileFormat.aacLc
              : formats.first,
          device: _device,
        ),
      );
      _session = session;
      session.levels.listen((AudioLevel l) {
        if (mounted) setState(() => _level = l);
      });
      _tick = Timer.periodic(const Duration(milliseconds: 250), (_) {
        if (mounted) setState(() {});
      });
      setState(() => _state = MediaRecordButtonState.recording);
    } on MediaException catch (e) {
      setState(() {
        _state = MediaRecordButtonState.idle;
        _message = e.message;
      });
    }
  }

  Future<void> _stop() async {
    setState(() => _state = MediaRecordButtonState.stopping);
    _tick?.cancel();
    try {
      widget.onRecorded(await _session!.stop());
    } on MediaException catch (e) {
      _message = e.message;
    }
    if (mounted) {
      setState(() {
        _state = MediaRecordButtonState.idle;
        _level = null;
      });
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _tick?.cancel();
    unawaited(_recorder?.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      MediaDevicePicker(
        label: 'Microphone',
        devices: _devices,
        selected: _device,
        enabled: _state == MediaRecordButtonState.idle,
        onChanged: (MediaDevice? d) => setState(() => _device = d),
      ),
      const SizedBox(height: 8),
      MediaLevelMeter(level: _level),
      const SizedBox(height: 8),
      MediaRecordButton(
        state: _state,
        elapsed: _session?.elapsed,
        unavailableReason: _can?.reason,
        onRecord: _record,
        onStop: _stop,
      ),
      if (_message.isNotEmpty) Text(_message),
    ],
  );
}

/// Records a video from a camera the user picks, its live picture on
/// screen.
class CameraRecordPanel extends StatefulWidget {
  const CameraRecordPanel({
    required this.createCamera,
    required this.onRecorded,
    super.key,
  });

  /// Makes the camera recorder when the panel is shown; the panel disposes
  /// it. [ChainPlatform.createCamera] in the chain's screen.
  final ChainCamera Function() createCamera;

  /// Told each recording when it is stopped.
  final void Function(MediaRecording recording) onRecorded;

  @override
  State<CameraRecordPanel> createState() => _CameraRecordPanelState();
}

class _CameraRecordPanelState extends State<CameraRecordPanel> {
  late final ChainCamera _camera = widget.createCamera();
  VideoRecorderCapabilities? _can;
  List<MediaDevice> _cameras = [];
  MediaDevice? _device;
  OpenedVideoCamera? _opened;
  RecordingSession? _session;
  MediaRecordButtonState _state = MediaRecordButtonState.starting;
  Timer? _tick;
  String _message = '';

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final MediaVideoRecorder recorder = _camera.recorder;
    await recorder.permission(request: true);
    final VideoRecorderCapabilities can = await recorder.capabilities();
    if (!mounted) return;
    setState(() => _can = can);
    if (!can.available) {
      setState(() => _state = MediaRecordButtonState.unavailable);
      return;
    }
    _cameras = await recorder.devices();
    await _open(_device);
  }

  Future<void> _open(MediaDevice? device) async {
    final OpenedVideoCamera? old = _opened;
    setState(() {
      _opened = null;
      _device = device;
      _state = MediaRecordButtonState.starting;
    });
    await old?.close();
    try {
      final OpenedVideoCamera opened = await _camera.open(device);
      if (!mounted) {
        await opened.close();
        return;
      }
      setState(() {
        _opened = opened;
        _state = MediaRecordButtonState.idle;
      });
    } on MediaException catch (e) {
      if (!mounted) return;
      setState(() {
        _state = MediaRecordButtonState.unavailable;
        _message = e.message;
      });
    }
  }

  Future<void> _record() async {
    _session = await _opened!.record();
    _tick = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (mounted) setState(() {});
    });
    setState(() => _state = MediaRecordButtonState.recording);
  }

  Future<void> _stop() async {
    _tick?.cancel();
    setState(() => _state = MediaRecordButtonState.stopping);
    try {
      widget.onRecorded(await _session!.stop());
    } on MediaException catch (e) {
      _message = e.message;
    }
    if (mounted) setState(() => _state = MediaRecordButtonState.idle);
  }

  @override
  void dispose() {
    _tick?.cancel();
    unawaited(_opened?.close());
    unawaited(_camera.recorder.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      MediaDevicePicker(
        label: 'Camera',
        devices: _cameras,
        selected: _device,
        enabled: _state == MediaRecordButtonState.idle,
        onChanged: (MediaDevice? d) => unawaited(_open(d)),
      ),
      const SizedBox(height: 8),
      SizedBox(height: 240, child: VideoCameraPreview(camera: _opened)),
      const SizedBox(height: 8),
      MediaRecordButton(
        state: _state,
        elapsed: _session?.elapsed,
        unavailableReason: _can?.reason ?? _message,
        onRecord: _record,
        onStop: _stop,
      ),
      if (_message.isNotEmpty) Text(_message),
    ],
  );
}
