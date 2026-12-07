/// The two ways the example records a source: sound alone with the
/// microphone, or a video with the camera. Each panel hands the recording
/// on when it is stopped.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:tom_media_capture_camera/tom_media_capture_camera.dart';
import 'package:tom_media_capture_record/tom_media_capture_record.dart';
import 'package:tom_media_ui/tom_media_ui.dart';

import 'platform.dart';

/// Records sound from a microphone the user picks.
class AudioRecordPanel extends StatefulWidget {
  const AudioRecordPanel({required this.onRecorded, super.key});

  final void Function(MediaRecording recording) onRecorded;

  @override
  State<AudioRecordPanel> createState() => _AudioRecordPanelState();
}

class _AudioRecordPanelState extends State<AudioRecordPanel> {
  RecordAudioRecorder? _recorder;
  AudioRecorderCapabilities? _can;
  List<MediaDevice> _devices = [];
  MediaDevice? _device;
  AudioRecordingSession? _session;
  MediaRecordButtonState _state = MediaRecordButtonState.starting;
  AudioLevel? _level;
  Timer? _tick;
  String _message = '';

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final RecordAudioRecorder recorder = RecordAudioRecorder(
      host: await createRecordHost(),
    );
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
      // AAC where the platform records it: what a phone's recording is.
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
      session.levels.listen((AudioLevel l) => setState(() => _level = l));
      _tick = Timer.periodic(
        const Duration(milliseconds: 250),
        (_) => setState(() {}),
      );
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

/// Records a video from a camera the user picks, the preview on screen.
class VideoRecordPanel extends StatefulWidget {
  const VideoRecordPanel({required this.onRecorded, super.key});

  final void Function(MediaRecording recording) onRecorded;

  @override
  State<VideoRecordPanel> createState() => _VideoRecordPanelState();
}

class _VideoRecordPanelState extends State<VideoRecordPanel> {
  final CameraVideoRecorder _recorder = createVideoRecorder();
  VideoRecorderCapabilities? _can;
  List<MediaDevice> _cameras = [];
  MediaDevice? _camera;
  OpenedCamera? _opened;
  CameraRecordingSession? _session;
  MediaRecordButtonState _state = MediaRecordButtonState.starting;
  Timer? _tick;
  String _message = '';

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    await _recorder.permission(request: true);
    final VideoRecorderCapabilities can = await _recorder.capabilities();
    if (!mounted) return;
    setState(() => _can = can);
    if (!can.available) {
      setState(() => _state = MediaRecordButtonState.unavailable);
      return;
    }
    _cameras = await _recorder.devices();
    await _open(_camera);
  }

  Future<void> _open(MediaDevice? camera) async {
    final OpenedCamera? old = _opened;
    setState(() {
      _opened = null;
      _camera = camera;
      _state = MediaRecordButtonState.starting;
    });
    await old?.close();
    try {
      final OpenedCamera opened = await _recorder.open(
        VideoRecordingSettings(camera: camera),
      );
      if (!mounted) {
        await opened.close();
        return;
      }
      setState(() {
        _opened = opened;
        _state = MediaRecordButtonState.idle;
      });
    } on MediaException catch (e) {
      setState(() {
        _state = MediaRecordButtonState.unavailable;
        _message = e.message;
      });
    }
  }

  Future<void> _record() async {
    _session = await _opened!.record();
    _tick = Timer.periodic(
      const Duration(milliseconds: 250),
      (_) => setState(() {}),
    );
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
    unawaited(_recorder.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      MediaDevicePicker(
        label: 'Camera',
        devices: _cameras,
        selected: _camera,
        enabled: _state == MediaRecordButtonState.idle,
        onChanged: (MediaDevice? d) => unawaited(_open(d)),
      ),
      const SizedBox(height: 8),
      SizedBox(height: 240, child: MediaCameraPreview(camera: _opened)),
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
