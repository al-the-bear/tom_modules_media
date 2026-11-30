/// Records video with `tom_media_capture_camera`.
///
/// `flutter run` shows the camera's preview (a waiting state while it
/// starts), the camera to choose and the record button. With
/// `--dart-define=CHECK=true` it records three seconds instead, with the
/// preview on screen, and prints the result as one line,
/// `CAMERA_CHECK {json}`.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:tom_media_capture_camera/tom_media_capture_camera.dart';
import 'package:tom_media_ui/tom_media_ui.dart';

import 'recorder.dart';

const bool _checkMode = bool.fromEnvironment('CHECK');

/// The check's report once it has run: its failures under `failures`.
final Completer<Map<String, Object?>> cameraCheck = Completer();

void main() => runApp(const CameraExampleApp(check: _checkMode));

class CameraExampleApp extends StatelessWidget {
  const CameraExampleApp({super.key, this.check = false});

  /// Records three seconds by itself and reports to [cameraCheck].
  final bool check;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Recording video',
    theme: ThemeData(colorSchemeSeed: Colors.indigo),
    home: CameraScreen(check: check),
  );
}

class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key, required this.check});

  final bool check;

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> {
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
    unawaited(widget.check ? _runCheck() : _load());
  }

  void _say(String message) {
    if (mounted) setState(() => _message = message);
  }

  Future<void> _load() async {
    final VideoRecorderCapabilities can = await _recorder.capabilities();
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
        onProgress: (p) => _say(p.note ?? ''),
      );
      setState(() {
        _opened = opened;
        _state = MediaRecordButtonState.idle;
      });
    } on MediaException catch (error) {
      setState(() => _state = MediaRecordButtonState.unavailable);
      _say(error.message);
    }
  }

  Future<void> _record() async {
    final CameraRecordingSession session = await _opened!.record();
    _session = session;
    _tick = Timer.periodic(
      const Duration(milliseconds: 250),
      (_) => setState(() {}),
    );
    setState(() => _state = MediaRecordButtonState.recording);
  }

  Future<MediaRecording?> _stop() async {
    _tick?.cancel();
    setState(() => _state = MediaRecordButtonState.stopping);
    MediaRecording? recording;
    try {
      recording = await _session!.stop();
      _say(
        'Saved ${recording.source.label}: ${recording.mimeType}, '
        '${recording.width}×${recording.height}, '
        '${recording.duration.inMilliseconds / 1000} s, '
        '${recording.sizeBytes ?? '?'} bytes.',
      );
    } on MediaException catch (error) {
      _say(error.message);
    }
    setState(() => _state = MediaRecordButtonState.idle);
    return recording;
  }

  /// Records three seconds with the preview on screen and verifies it.
  Future<void> _runCheck() async {
    final Map<String, Object?> report = {};
    final List<String> failures = [];
    report['failures'] = failures;
    try {
      final VideoRecorderCapabilities can = await _recorder.capabilities();
      report['capabilities'] = can.toJson();
      if (!can.available) {
        failures.add('capabilities: ${can.reason}');
      } else {
        report['permission'] = (await _recorder.permission(request: true)).name;
        report['cameras'] = [
          for (final d in await _recorder.devices()) d.label,
        ];
        final Stopwatch clock = Stopwatch()..start();
        await _open(null);
        report['openMs'] = clock.elapsedMilliseconds;
        report['pictureSize'] = '${_opened?.pictureSize}';
        if (_opened == null) {
          failures.add('the camera did not open: $_message');
        } else {
          await _record();
          await Future<void>.delayed(const Duration(seconds: 3));
          final MediaRecording? recording = await _stop();
          if (recording == null) {
            failures.add('nothing was recorded: $_message');
          } else {
            report['recording'] = recording.toJson();
            final double seconds = recording.duration.inMilliseconds / 1000;
            // A camera keeps recording while it starts and stops: up to a
            // second each on Android's CameraX (research § 11.2).
            if (seconds < 2 || seconds > 4.5) {
              failures.add('$seconds s recorded');
            }
            if (recording.mimeType != can.mimeType) {
              failures.add('${recording.mimeType}, not ${can.mimeType}');
            }
            if ((recording.width ?? 0) <= 0) failures.add('no picture size');
            if ((await _session!.ended).reason != RecordingEndReason.stopped) {
              failures.add('ended ${await _session!.ended}');
            }
          }
        }
      }
    } on Object catch (error) {
      failures.add('$error');
    }
    debugPrint('CAMERA_CHECK ${jsonEncode(report)}');
    // Short enough for a log that cuts long lines (Android's logcat).
    debugPrint('CAMERA_CHECK_FAILURES ${jsonEncode(failures)}');
    _say(failures.isEmpty ? 'Check passed.' : failures.join('\n'));
    cameraCheck.complete(report);
  }

  @override
  void dispose() {
    _tick?.cancel();
    unawaited(_recorder.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Recording video')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        MediaDevicePicker(
          label: 'Camera',
          devices: _cameras,
          selected: _camera,
          enabled: _state == MediaRecordButtonState.idle,
          onChanged: (d) => unawaited(_open(d)),
        ),
        const SizedBox(height: 12),
        SizedBox(height: 300, child: MediaCameraPreview(camera: _opened)),
        const SizedBox(height: 12),
        MediaRecordButton(
          state: _state,
          elapsed: _session?.elapsed,
          unavailableReason: _can?.reason ?? _message,
          onRecord: _record,
          onStop: _stop,
          onPause: (_can?.pause ?? false)
              ? () async {
                  await _session!.pause();
                  setState(() => _state = MediaRecordButtonState.paused);
                }
              : null,
          onResume: () async {
            await _session!.resume();
            setState(() => _state = MediaRecordButtonState.recording);
          },
        ),
        const SizedBox(height: 12),
        SelectableText(_message),
      ],
    ),
  );
}
