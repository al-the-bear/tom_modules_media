/// The sound recording panel: the microphone and the format to choose, a
/// level meter and the record button.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:tom_media_capture/tom_media_capture.dart';
import 'package:tom_media_ui/tom_media_ui.dart';

/// Records sound through [recorder]: the microphone and the format to
/// choose, a level meter while recording, the record button with pause
/// where the recorder offers it, and what was saved.
///
/// Takes the API's [MediaAudioRecorder] rather than building one, so the
/// host decides the implementation and where recordings go, and the panel
/// adds no plugin to it. The host keeps the recorder and disposes it; the
/// panel cancels a recording still running when it goes away.
///
/// [onRecorded] is told each recording when it is stopped: the whole
/// chain's screen records with this panel and hands the recording to its
/// next step.
///
/// The panel is a scrolling body without a [Scaffold], to sit under the
/// host's own app bar or in a tab; with [scrollable] false it is a column
/// for a host that scrolls itself.
class AudioRecorderPanel extends StatefulWidget {
  const AudioRecorderPanel({
    super.key,
    required this.recorder,
    this.initialFormat = AudioFileFormat.aacLc,
    this.onRecorded,
    this.scrollable = true,
  });

  /// The recorder the panel records through; owned by the host.
  final MediaAudioRecorder recorder;

  /// The format chosen at first, when the recorder offers it; else its
  /// first format.
  final AudioFileFormat initialFormat;

  /// Told each recording when it is stopped.
  final void Function(MediaRecording recording)? onRecorded;

  /// Whether the panel scrolls itself; false: a column inside the host's
  /// scrolling view.
  final bool scrollable;

  @override
  State<AudioRecorderPanel> createState() => _AudioRecorderPanelState();
}

class _AudioRecorderPanelState extends State<AudioRecorderPanel> {
  AudioRecorderCapabilities? _can;
  List<MediaDevice> _devices = [];
  MediaDevice? _device;
  late AudioFileFormat _format = widget.initialFormat;
  AudioRecordingSession? _session;
  StreamSubscription<AudioLevel>? _levels;
  MediaRecordButtonState _state = MediaRecordButtonState.idle;
  AudioLevel? _level;
  Timer? _tick;
  String _message = '';

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final MediaAudioRecorder recorder = widget.recorder;
    await recorder.permission(request: true);
    final AudioRecorderCapabilities can = await recorder.capabilities();
    final List<MediaDevice> devices = can.available
        ? await recorder.devices()
        : const [];
    if (!mounted) return;
    setState(() {
      _can = can;
      _devices = devices;
      if (can.available && !can.formats.contains(_format)) {
        _format = can.formats.first;
      }
      _state = can.available
          ? MediaRecordButtonState.idle
          : MediaRecordButtonState.unavailable;
    });
  }

  void _say(String message) {
    if (mounted) setState(() => _message = message);
  }

  void _show(void Function() change) {
    if (mounted) setState(change);
  }

  Future<void> _record() async {
    _show(() => _state = MediaRecordButtonState.starting);
    try {
      final AudioRecordingSession session = await widget.recorder.start(
        AudioRecordingSettings(format: _format, device: _device),
      );
      _session = session;
      _levels = session.levels.listen((level) => _show(() => _level = level));
      unawaited(
        session.ended.then((end) {
          if (end.bySystem) _say('The recording ended: $end');
        }),
      );
      _tick = Timer.periodic(
        const Duration(milliseconds: 250),
        (_) => _show(() {}),
      );
      _show(() => _state = MediaRecordButtonState.recording);
      _say('Recording.');
    } on MediaException catch (error) {
      _show(() => _state = MediaRecordButtonState.idle);
      _say(error.message);
    }
  }

  Future<void> _stop() async {
    _show(() => _state = MediaRecordButtonState.stopping);
    _tick?.cancel();
    try {
      final MediaRecording recording = await _session!.stop();
      _say(
        'Saved ${recording.source.label}: ${recording.mimeType}, '
        '${recording.sampleRate} Hz, ${recording.channels} channel(s), '
        '${recording.duration.inMilliseconds / 1000} s, '
        '${recording.sizeBytes} bytes.',
      );
      widget.onRecorded?.call(recording);
    } on MediaException catch (error) {
      _say(error.message);
    }
    await _levels?.cancel();
    _levels = null;
    _show(() {
      _state = MediaRecordButtonState.idle;
      _level = null;
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    unawaited(_levels?.cancel());
    final AudioRecordingSession? session = _session;
    if (session != null && session.state != RecordingState.stopped) {
      unawaited(session.cancel());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AudioRecorderCapabilities? can = _can;
    final bool idle = _state == MediaRecordButtonState.idle;
    final List<Widget> children = [
      MediaDevicePicker(
        label: 'Microphone',
        devices: _devices,
        selected: _device,
        enabled: idle,
        onChanged: (d) => setState(() => _device = d),
      ),
      const SizedBox(height: 12),
      DropdownButtonFormField<AudioFileFormat>(
        key: ValueKey(can?.formats),
        initialValue: can?.formats.contains(_format) ?? false ? _format : null,
        decoration: const InputDecoration(labelText: 'Format'),
        items: [
          for (final f in can?.formats ?? const <AudioFileFormat>[])
            DropdownMenuItem(value: f, child: Text(f.name)),
        ],
        onChanged: idle ? (f) => setState(() => _format = f ?? _format) : null,
      ),
      const SizedBox(height: 16),
      MediaLevelMeter(level: _level),
      const SizedBox(height: 16),
      MediaRecordButton(
        state: _state,
        elapsed: _session?.elapsed,
        unavailableReason: can?.reason,
        onRecord: _record,
        onStop: _stop,
        onPause: (can?.pause ?? false)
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
      if ((can?.requirements ?? const []).isNotEmpty) ...[
        const SizedBox(height: 12),
        Text('More formats need: ${can!.requirements.join('; ')}'),
      ],
      const SizedBox(height: 16),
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
