/// The `tom_media_ui` widgets fed by a simulated recording.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:tom_media_ui/tom_media_ui.dart';

void main() => runApp(const MediaUiExampleApp());

class MediaUiExampleApp extends StatelessWidget {
  const MediaUiExampleApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Media widgets',
    theme: ThemeData(colorSchemeSeed: Colors.teal),
    home: const MediaUiExample(),
  );
}

class MediaUiExample extends StatefulWidget {
  const MediaUiExample({super.key});

  @override
  State<MediaUiExample> createState() => _MediaUiExampleState();
}

class _MediaUiExampleState extends State<MediaUiExample> {
  static const List<MediaDevice> _microphones = [
    MediaDevice(
      id: 'a',
      label: 'Built-in microphone',
      kind: MediaDeviceKind.microphone,
    ),
    MediaDevice(
      id: 'b',
      label: 'USB headset',
      kind: MediaDeviceKind.microphone,
    ),
  ];

  MediaDevice? _microphone;
  MediaRecordButtonState _state = MediaRecordButtonState.idle;
  AudioLevel? _level;
  Duration _elapsed = Duration.zero;
  Timer? _timer;
  final math.Random _random = math.Random();

  /// A made-up level ten times a second: speech-like, now and then loud.
  void _tick(Timer _) {
    if (_state != MediaRecordButtonState.recording) return;
    _elapsed += const Duration(milliseconds: 100);
    final double loud = _random.nextDouble();
    final double dbfs = -45 + 40 * loud * loud;
    setState(() => _level = AudioLevel(dbfs: dbfs, at: _elapsed));
  }

  Future<void> _record() async {
    setState(() => _state = MediaRecordButtonState.starting);
    await Future<void>.delayed(const Duration(milliseconds: 600));
    _elapsed = Duration.zero;
    _timer = Timer.periodic(const Duration(milliseconds: 100), _tick);
    setState(() => _state = MediaRecordButtonState.recording);
  }

  Future<void> _stop() async {
    _timer?.cancel();
    setState(() => _state = MediaRecordButtonState.stopping);
    await Future<void>.delayed(const Duration(milliseconds: 400));
    setState(() {
      _state = MediaRecordButtonState.idle;
      _level = null;
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Media widgets')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        MediaDevicePicker(
          label: 'Microphone',
          devices: _microphones,
          selected: _microphone,
          enabled: _state == MediaRecordButtonState.idle,
          onChanged: (d) => setState(() => _microphone = d),
        ),
        const SizedBox(height: 16),
        MediaLevelMeter(level: _level),
        const SizedBox(height: 16),
        MediaRecordButton(
          state: _state,
          elapsed: _elapsed,
          onRecord: _record,
          onStop: _stop,
          onPause: () => setState(() => _state = MediaRecordButtonState.paused),
          onResume: () =>
              setState(() => _state = MediaRecordButtonState.recording),
        ),
        const SizedBox(height: 24),
        const Text('Unavailable:'),
        const SizedBox(height: 8),
        const MediaRecordButton(
          state: MediaRecordButtonState.unavailable,
          unavailableReason: 'There is no microphone.',
        ),
      ],
    ),
  );
}
