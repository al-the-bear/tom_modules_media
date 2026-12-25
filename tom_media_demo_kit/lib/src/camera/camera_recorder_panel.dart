/// The video recording panel: the camera to choose, its preview and the
/// record button.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:tom_media_capture/tom_media_capture.dart';
import 'package:tom_media_ui/tom_media_ui.dart';

import 'camera_check.dart';
import 'opened_video_camera.dart';
import 'video_camera_preview.dart';

/// Records video: the camera to choose, its preview (with a waiting state
/// while it starts), the record button with pause where the recorder offers
/// it, and what was saved.
///
/// Takes the API's [MediaVideoRecorder] for what can be recorded and from
/// which cameras, and [open] for the camera with its preview, which the
/// recording API does not have; the host passes both from its
/// implementation, so the panel adds no camera plugin to it. The host keeps
/// the recorder and disposes it; the panel closes the camera it opened.
///
/// With [check] the panel runs [runCameraCheck] instead of opening the
/// camera for the user, with the preview on screen, and gives the result to
/// [onCheck]: an example's unattended run and its integration test.
///
/// [onRecorded] is told each recording when it is stopped: the whole
/// chain's screen records with this panel and hands the recording to its
/// next step.
///
/// A scrolling body without a [Scaffold], to sit under the host's own app
/// bar or in a tab; with [scrollable] false a column for a host that
/// scrolls itself.
class CameraRecorderPanel extends StatefulWidget {
  const CameraRecorderPanel({
    super.key,
    required this.recorder,
    required this.open,
    this.check = false,
    this.onCheck,
    this.previewHeight = 300,
    this.onRecorded,
    this.scrollable = true,
  });

  /// The recorder asked what can be recorded and which cameras there are;
  /// owned by the host.
  final MediaVideoRecorder recorder;

  /// Opens a camera for its preview; the host wraps its implementation.
  final VideoCameraOpener open;

  /// Runs the camera check by itself instead of waiting for the user.
  final bool check;

  /// Told the check's result once it has run.
  final void Function(CameraCheck result)? onCheck;

  /// The height of the preview.
  final double previewHeight;

  /// Told each recording when it is stopped.
  final void Function(MediaRecording recording)? onRecorded;

  /// Whether the panel scrolls itself; false: a column inside the host's
  /// scrolling view.
  final bool scrollable;

  @override
  State<CameraRecorderPanel> createState() => _CameraRecorderPanelState();
}

class _CameraRecorderPanelState extends State<CameraRecorderPanel> {
  VideoRecorderCapabilities? _can;
  List<MediaDevice> _cameras = [];
  MediaDevice? _camera;
  OpenedVideoCamera? _opened;
  RecordingSession? _session;
  MediaRecordButtonState _state = MediaRecordButtonState.starting;
  Timer? _tick;
  String _message = '';
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    unawaited(widget.check ? _runCheck() : _load());
  }

  void _say(String message) {
    if (mounted) setState(() => _message = message);
  }

  void _show(void Function() change) {
    if (mounted) setState(change);
  }

  Future<void> _load() async {
    await widget.recorder.permission(request: true);
    final VideoRecorderCapabilities can = await widget.recorder.capabilities();
    _show(() => _can = can);
    if (!can.available) {
      _show(() => _state = MediaRecordButtonState.unavailable);
      return;
    }
    _cameras = await widget.recorder.devices();
    await _open(_camera);
  }

  Future<void> _open(MediaDevice? camera) async {
    final OpenedVideoCamera? old = _opened;
    _show(() {
      _opened = null;
      _camera = camera;
      _state = MediaRecordButtonState.starting;
    });
    await old?.close();
    try {
      final OpenedVideoCamera opened = await widget.open(
        VideoRecordingSettings(camera: camera),
        onProgress: (p) => _say(p.note ?? ''),
      );
      _took(opened);
    } on MediaException catch (error) {
      _show(() => _state = MediaRecordButtonState.unavailable);
      _say(error.message);
    }
  }

  /// Shows [opened]; closes it at once when the panel has gone meanwhile.
  void _took(OpenedVideoCamera opened) {
    if (_disposed) {
      unawaited(opened.close());
      return;
    }
    setState(() {
      _opened = opened;
      _state = MediaRecordButtonState.idle;
    });
  }

  Future<void> _record() async {
    try {
      final RecordingSession session = await _opened!.record();
      _session = session;
    } on MediaException catch (error) {
      _say(error.message);
      return;
    }
    _tick = Timer.periodic(
      const Duration(milliseconds: 250),
      (_) => _show(() {}),
    );
    _show(() => _state = MediaRecordButtonState.recording);
  }

  Future<void> _stop() async {
    _tick?.cancel();
    _show(() => _state = MediaRecordButtonState.stopping);
    try {
      final MediaRecording recording = await _session!.stop();
      _say(
        'Saved ${recording.source.label}: ${recording.mimeType}, '
        '${recording.width}×${recording.height}, '
        '${recording.duration.inMilliseconds / 1000} s, '
        '${recording.sizeBytes ?? '?'} bytes.',
      );
      widget.onRecorded?.call(recording);
    } on MediaException catch (error) {
      _say(error.message);
    }
    _show(() => _state = MediaRecordButtonState.idle);
  }

  Future<void> _runCheck() async {
    final CameraCheck result = await runCameraCheck(
      widget.recorder,
      open: widget.open,
      onCameraOpened: _took,
      log: _say,
    );
    _say(
      result.failures.isEmpty ? 'Check passed.' : result.failures.join('\n'),
    );
    widget.onCheck?.call(result);
  }

  @override
  void dispose() {
    _disposed = true;
    _tick?.cancel();
    unawaited(_opened?.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final List<Widget> children = [
      MediaDevicePicker(
        label: 'Camera',
        devices: _cameras,
        selected: _camera,
        enabled: _state == MediaRecordButtonState.idle,
        onChanged: (d) => unawaited(_open(d)),
      ),
      const SizedBox(height: 12),
      SizedBox(
        height: widget.previewHeight,
        child: VideoCameraPreview(camera: _opened),
      ),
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
                _show(() => _state = MediaRecordButtonState.paused);
              }
            : null,
        onResume: () async {
          await _session!.resume();
          _show(() => _state = MediaRecordButtonState.recording);
        },
      ),
      const SizedBox(height: 12),
      SelectableText(_message),
    ];
    return widget.scrollable
        ? ListView(padding: const EdgeInsets.all(16), children: children)
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: children,
          );
  }
}
