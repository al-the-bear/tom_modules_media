/// The video recording check: a moment of video is recorded with the
/// camera's preview open and what was recorded is verified.
library;

import 'dart:async';

import 'package:flutter/widgets.dart' show Size;
import 'package:tom_media_capture/tom_media_capture.dart';

import '../report.dart';
import 'opened_video_camera.dart';

/// What [runCameraCheck] found: the capabilities, the camera's start time,
/// the recording, and the bounds missed.
///
/// A [DemoCheckResult]; its [report] carries the [failures] too, under
/// `failures`, so the one printed line holds the verdict.
final class CameraCheck implements DemoCheckResult {
  CameraCheck() {
    report['failures'] = failures;
  }

  @override
  final Map<String, Object?> report = {};
  @override
  final List<String> failures = [];
}

/// [size] as the report writes it, `1280x720`; null when unknown. Written
/// out rather than through `Size.toString`, which a release build removes
/// (every `dart:ui` class's `toString` reads `Instance of 'Size'` there).
String? demoPictureSize(Size? size) =>
    size == null ? null : '${size.width.round()}x${size.height.round()}';

/// Opens the first camera through [open], records [length] from it and
/// verifies the length, the format the capabilities promised, the picture
/// size and how the session ended.
///
/// Records through an opened camera rather than [MediaVideoRecorder.start]
/// because that is how a user records: with the preview running, which
/// changes how long a camera takes to start and stop. [onCameraOpened] is
/// given the camera as soon as it runs, so a screen shows its preview while
/// the check records; whoever takes it closes it. Without [onCameraOpened]
/// the check closes the camera itself. [log] is told each step.
Future<CameraCheck> runCameraCheck(
  MediaVideoRecorder recorder, {
  required VideoCameraOpener open,
  void Function(OpenedVideoCamera camera)? onCameraOpened,
  Duration length = const Duration(seconds: 3),
  void Function(String line)? log,
}) async {
  final CameraCheck check = CameraCheck();
  final Map<String, Object?> report = check.report;
  final List<String> failures = check.failures;
  OpenedVideoCamera? camera;
  try {
    final VideoRecorderCapabilities can = await recorder.capabilities();
    report['capabilities'] = can.toJson();
    if (!can.available) {
      failures.add('capabilities: ${can.reason}');
      return check;
    }
    log?.call('Asking for the permission to record');
    report['permission'] = (await recorder.permission(request: true)).name;
    report['cameras'] = [for (final d in await recorder.devices()) d.label];
    final Stopwatch clock = Stopwatch()..start();
    try {
      camera = await open(
        const VideoRecordingSettings(),
        onProgress: (p) {
          if (p.note != null) log?.call(p.note!);
        },
      );
    } on MediaException catch (error) {
      report['openMs'] = clock.elapsedMilliseconds;
      report['pictureSize'] = null;
      failures.add('the camera did not open: ${error.message}');
      return check;
    }
    report['openMs'] = clock.elapsedMilliseconds;
    report['pictureSize'] = demoPictureSize(camera.pictureSize);
    onCameraOpened?.call(camera);

    log?.call('Recording ${length.inSeconds} s');
    final RecordingSession session = await camera.record();
    await Future<void>.delayed(length);
    final MediaRecording recording;
    try {
      recording = await session.stop();
    } on MediaException catch (error) {
      failures.add('nothing was recorded: ${error.message}');
      return check;
    }
    log?.call('Saved ${recording.source.label}');
    report['recording'] = recording.toJson();
    final double seconds = recording.duration.inMilliseconds / 1000;
    final double target = length.inMilliseconds / 1000;
    // A camera keeps recording while it starts and stops: up to a second
    // each on Android's CameraX (`media_measurements.md` §2).
    if (seconds < target - 1 || seconds > target + 1.5) {
      failures.add('$seconds s recorded');
    }
    if (recording.mimeType != can.mimeType) {
      failures.add('${recording.mimeType}, not ${can.mimeType}');
    }
    if ((recording.width ?? 0) <= 0) failures.add('no picture size');
    if ((await session.ended).reason != RecordingEndReason.stopped) {
      failures.add('ended ${await session.ended}');
    }
  } on Object catch (error) {
    failures.add('$error');
  } finally {
    if (onCameraOpened == null) await camera?.close();
  }
  return check;
}
