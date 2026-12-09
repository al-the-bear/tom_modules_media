/// The sound recording check: every format offered is recorded for a moment
/// and what was recorded is verified.
library;

import 'dart:async';

import 'package:tom_media_capture/tom_media_capture.dart';

import '../report.dart';

/// What [runAudioRecorderCheck] found: the figures of every format recorded
/// and the bounds missed.
///
/// A [DemoCheckResult], so an example prints it, an integration test asserts
/// on its [failures] and the demo application shows it in a check page alike.
final class AudioRecorderCheck implements DemoCheckResult {
  @override
  final Map<String, Object?> report = {};
  @override
  final List<String> failures = [];

  void _expect(bool ok, String what) {
    if (!ok) failures.add(what);
  }
}

/// Records each format [recorder] offers for [seconds], pausing the first
/// once, and verifies duration, levels, samples and the format as recorded.
///
/// Takes the API's [MediaAudioRecorder], so the check holds any
/// implementation to the same bounds; [log] is told each step, for the
/// progress lines of a check page.
Future<AudioRecorderCheck> runAudioRecorderCheck(
  MediaAudioRecorder recorder, {
  Duration seconds = const Duration(seconds: 2),
  void Function(String line)? log,
}) async {
  final AudioRecorderCheck check = AudioRecorderCheck();
  log?.call('Asking for the permission to record');
  final MediaPermissionState permission = await recorder.permission(
    request: true,
    timeout: const Duration(seconds: 45),
  );
  check.report['permission'] = permission.name;
  check._expect(permission.allowsRecording, 'permission: ${permission.name}');
  if (!permission.allowsRecording) return check;

  final List<MediaDevice> devices = await recorder.devices();
  check.report['devices'] = [for (final d in devices) d.label];
  final AudioRecorderCapabilities can = await recorder.capabilities();
  check.report['capabilities'] = can.toJson();
  check._expect(can.available, 'capabilities: ${can.reason}');
  if (!can.available) return check;
  check._expect(
    can.formats.contains(AudioFileFormat.wav),
    'WAV is offered everywhere',
  );

  final List<Map<String, Object?>> runs = [];
  for (final AudioFileFormat format in can.formats) {
    log?.call('Recording ${format.name}');
    final Map<String, Object?> run = {'format': format.name};
    runs.add(run);
    try {
      final AudioRecordingSession session = await recorder.start(
        AudioRecordingSettings(format: format, sampleRate: 16000),
      );
      int levels = 0;
      int frames = 0;
      final Stopwatch sinceStart = Stopwatch()..start();
      int? firstSampleMs;
      final StreamSubscription<AudioLevel> l = session.levels.listen(
        (_) => levels++,
      );
      final StreamSubscription<AudioChunk> s = session.samples.listen((chunk) {
        firstSampleMs ??= sinceStart.elapsedMilliseconds;
        frames += chunk.frames;
      });
      await Future<void>.delayed(seconds);
      final bool pauses = format == can.formats.first && can.pause;
      if (pauses) {
        await session.pause();
        await Future<void>.delayed(const Duration(milliseconds: 500));
        await session.resume();
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
      final MediaRecording recording = await session.stop();
      await l.cancel();
      await s.cancel();
      final double expected =
          seconds.inMilliseconds / 1000 + (pauses ? 0.5 : 0);
      final double got = recording.duration.inMilliseconds / 1000;
      run.addAll({
        'recording': recording.toJson()..remove('source'),
        'source': recording.source.label,
        'levels': levels,
        'sampleFrames': frames,
        'firstSampleMs': ?firstSampleMs,
        'expectedSeconds': expected,
      });
      check
        .._expect(
          (got - expected).abs() < 0.6,
          '${format.name}: $got s recorded, about $expected expected',
        )
        .._expect(levels >= 10, '${format.name}: only $levels levels')
        .._expect(
          (recording.sizeBytes ?? 1) > 0,
          '${format.name}: an empty file',
        )
        .._expect(
          (await session.ended).reason == RecordingEndReason.stopped,
          '${format.name}: ended ${await session.ended}',
        );
      if (format == AudioFileFormat.wav) {
        check._expect(
          frames > (recording.sampleRate ?? 16000) * expected * 0.7,
          'wav: $frames sample frames delivered',
        );
      }
    } on Object catch (error) {
      run['error'] = '$error';
      check.failures.add('${format.name}: $error');
    }
  }
  check.report['runs'] = runs;
  check.report['failures'] = check.failures;
  return check;
}
