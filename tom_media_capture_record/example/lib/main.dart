/// Records sound with `tom_media_capture_record`.
///
/// `flutter run` shows a screen with the microphone and the format to
/// choose, a level meter and the record button. With
/// `--dart-define=CHECK=true` it records every format offered instead and
/// prints the result as one line, `RECORD_CHECK {json}`.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:tom_media_capture_record/tom_media_capture_record.dart';
import 'package:tom_media_ui/tom_media_ui.dart';

import 'check.dart';
import 'host.dart';

const bool _check = bool.fromEnvironment('CHECK');

void main() => runApp(const RecordExampleApp());

class RecordExampleApp extends StatelessWidget {
  const RecordExampleApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Recording sound',
    theme: ThemeData(colorSchemeSeed: Colors.red),
    home: const RecordScreen(),
  );
}

class RecordScreen extends StatefulWidget {
  const RecordScreen({super.key});

  @override
  State<RecordScreen> createState() => _RecordScreenState();
}

class _RecordScreenState extends State<RecordScreen> {
  RecordAudioRecorder? _recorder;
  AudioRecorderCapabilities? _can;
  List<MediaDevice> _devices = [];
  MediaDevice? _device;
  AudioFileFormat _format = AudioFileFormat.aacLc;
  AudioRecordingSession? _session;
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
    final RecordAudioRecorder recorder = RecordAudioRecorder(
      host: await createRecordHost(),
    );
    _recorder = recorder;
    if (_check) {
      final RecordingCheck check = await runRecordingCheck(recorder);
      // One line a script can find in the run's output.
      debugPrint('RECORD_CHECK ${jsonEncode(check.report)}');
      // Short enough for a log that cuts long lines (Android's logcat).
      debugPrint('RECORD_CHECK_FAILURES ${jsonEncode(check.failures)}');
      _say(
        check.failures.isEmpty ? 'Check passed.' : check.failures.join('\n'),
      );
      return;
    }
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

  Future<void> _record() async {
    setState(() => _state = MediaRecordButtonState.starting);
    try {
      final AudioRecordingSession session = await _recorder!.start(
        AudioRecordingSettings(format: _format, device: _device),
      );
      _session = session;
      session.levels.listen((level) => setState(() => _level = level));
      unawaited(
        session.ended.then((end) {
          if (end.bySystem) _say('The recording ended: $end');
        }),
      );
      _tick = Timer.periodic(
        const Duration(milliseconds: 250),
        (_) => setState(() {}),
      );
      setState(() => _state = MediaRecordButtonState.recording);
      _say('Recording.');
    } on MediaException catch (error) {
      setState(() => _state = MediaRecordButtonState.idle);
      _say(error.message);
    }
  }

  Future<void> _stop() async {
    setState(() => _state = MediaRecordButtonState.stopping);
    _tick?.cancel();
    try {
      final MediaRecording recording = await _session!.stop();
      _say(
        'Saved ${recording.source.label}: ${recording.mimeType}, '
        '${recording.sampleRate} Hz, ${recording.channels} channel(s), '
        '${recording.duration.inMilliseconds / 1000} s, '
        '${recording.sizeBytes} bytes.',
      );
    } on MediaException catch (error) {
      _say(error.message);
    }
    setState(() {
      _state = MediaRecordButtonState.idle;
      _level = null;
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    unawaited(_recorder?.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AudioRecorderCapabilities? can = _can;
    final bool idle = _state == MediaRecordButtonState.idle;
    return Scaffold(
      appBar: AppBar(title: const Text('Recording sound')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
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
            initialValue: can?.formats.contains(_format) ?? false
                ? _format
                : null,
            decoration: const InputDecoration(labelText: 'Format'),
            items: [
              for (final f in can?.formats ?? const <AudioFileFormat>[])
                DropdownMenuItem(value: f, child: Text(f.name)),
            ],
            onChanged: idle
                ? (f) => setState(() => _format = f ?? _format)
                : null,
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
                    setState(() => _state = MediaRecordButtonState.paused);
                  }
                : null,
            onResume: () async {
              await _session!.resume();
              setState(() => _state = MediaRecordButtonState.recording);
            },
          ),
          if ((can?.requirements ?? const []).isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('More formats need: ${can!.requirements.join('; ')}'),
          ],
          const SizedBox(height: 16),
          SelectableText(_message),
        ],
      ),
    );
  }
}
