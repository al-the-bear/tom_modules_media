/// Records sound with `tom_media_capture_record`.
///
/// `flutter run` shows the kit's recording panel: the microphone and the
/// format to choose, a level meter and the record button. With
/// `--dart-define=CHECK=true` it records every format offered instead and
/// prints the result as one line, `RECORD_CHECK {json}`.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:tom_media_capture_record/tom_media_capture_record.dart';
import 'package:tom_media_demo_kit/record.dart';

import 'host.dart';
import 'package:tom_media_demo_kit/tom_media_demo_kit.dart' show demoCheckLines;

const bool _check = bool.fromEnvironment('CHECK');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final RecordAudioRecorder recorder = RecordAudioRecorder(
    host: await createRecordHost(),
  );
  runApp(RecordExampleApp(recorder: recorder, check: _check));
}

class RecordExampleApp extends StatelessWidget {
  const RecordExampleApp({
    super.key,
    required this.recorder,
    this.check = false,
  });

  final RecordAudioRecorder recorder;

  /// Records every format by itself and prints the report.
  final bool check;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Recording sound',
    theme: ThemeData(colorSchemeSeed: Colors.red),
    home: Scaffold(
      appBar: AppBar(title: const Text('Recording sound')),
      body: check
          ? _CheckRun(recorder: recorder)
          : AudioRecorderPanel(recorder: recorder),
    ),
  );
}

/// Runs the kit's check once and prints it for a script to find.
class _CheckRun extends StatefulWidget {
  const _CheckRun({required this.recorder});

  final RecordAudioRecorder recorder;

  @override
  State<_CheckRun> createState() => _CheckRunState();
}

class _CheckRunState extends State<_CheckRun> {
  String _message = 'Checking…';

  @override
  void initState() {
    super.initState();
    unawaited(_run());
  }

  Future<void> _run() async {
    final AudioRecorderCheck check = await runAudioRecorderCheck(
      widget.recorder,
    );
    // One line a script can find in the run's output, and the failures on a
    // line short enough for a log that cuts long lines (Android's logcat).
    demoCheckLines('RECORD_CHECK', check).forEach(debugPrint);
    if (!mounted) return;
    setState(
      () => _message = check.failures.isEmpty
          ? 'Check passed.'
          : check.failures.join('\n'),
    );
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [SelectableText(_message)],
  );
}
