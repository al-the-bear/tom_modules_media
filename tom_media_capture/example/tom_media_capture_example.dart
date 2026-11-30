// Recording as an application writes it, against the interface. The fake of
// `testing.dart` stands in for an implementation such as
// `tom_media_capture_record`.
import 'package:tom_media_capture/testing.dart';

Future<void> main() async {
  final MediaAudioRecorder recorder = FakeAudioRecorder();

  final can = await recorder.capabilities();
  if (!can.available) {
    print('Cannot record: ${can.reason}');
    return;
  }
  print('Formats: ${can.formats.map((f) => f.name).join(', ')}');

  final permission = await recorder.permission(request: true);
  if (!permission.allowsRecording) {
    print('The microphone is ${permission.name}.');
    return;
  }

  final microphones = await recorder.devices();
  final session = await recorder.start(
    AudioRecordingSettings(
      format: AudioFileFormat.aacLc,
      device: microphones.first,
    ),
  );
  session.levels.listen(
    (level) => print('level ${level.dbfs} dBFS, meter ${level.meter()}'),
  );

  // An implementation reports levels by itself; the fake is told to.
  (session as FakeRecordingSession).emitLevel(
    -24,
    const Duration(milliseconds: 100),
  );
  await Future<void>.delayed(Duration.zero);

  final MediaRecording recording = await session.stop();
  print('Recorded ${recording.source.label} as ${recording.mimeType}');
  await recorder.dispose();
}
