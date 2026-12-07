# tom_media_capture

> **Attribution.** The Tom Framework is developed by Peter Nicolai Alexis Kyaw.
> These packages are BSD-3-Clause licensed.

The recording API of the Tom media packages: what an application records
audio and video through. It holds interfaces, settings and descriptions and
no implementation, so depending on it brings no platform code. The
implementations are packages of their own, one for audio
(`tom_media_capture_record`) and one for video (`tom_media_capture_camera`),
and an application names the ones it wants: an audio-only application gets
no camera plugin. The repository's README says which packages exist.

## Features

- **Two recorders.** `MediaAudioRecorder` records sound from a microphone,
  `MediaVideoRecorder` video from a camera, with sound when asked.
- **Capabilities first.** `capabilities()` says before anything starts
  whether recording is possible here, which formats were seen to start,
  whether a recording can be paused, and what would have to be installed
  for more.
- **Permission with an end.** `permission(request: true)` asks the user and
  gives up after a time limit instead of waiting for ever on a dialog nobody
  answers.
- **Sessions.** A recording in progress reports its level about ten times a
  second, can pause and resume where the platform can, and ends with
  `stop()`, which gives a `MediaRecording` that says what was recorded, or
  with `cancel()`. An audio session also streams the raw samples, for a live
  transcript or analysis. `ended` says how a session ended, and whether the
  system ended it (a call, a lost device, a withdrawn permission); `stop()`
  then still gives what was recorded.
- **Typed refusals.** A start that cannot happen throws a `MediaException`:
  permission refused, no device, a format this platform does not record,
  unavailable.
- **Fakes.** `testing.dart` has `FakeAudioRecorder`, `FakeVideoRecorder`
  and `FakeRecordingSession` for the tests of applications and widgets.

## Installation

Add it from pub.dev, together with the implementation an application chooses:

```yaml
dependencies:
  tom_media_capture: ^0.1.1
```

Inside the Tom workspace the packages are taken by path (`path: ../tom_media_capture`).

## Quick start

```dart
import 'package:tom_media_capture/tom_media_capture.dart';

Future<MediaRecording?> record(MediaAudioRecorder recorder) async {
  final can = await recorder.capabilities();
  if (!can.available) {
    print(can.reason);
    return null;
  }
  if (!(await recorder.permission(request: true)).allowsRecording) {
    return null;
  }
  final session = await recorder.start(
    const AudioRecordingSettings(format: AudioFileFormat.aacLc),
  );
  session.levels.listen((level) => print(level.meter()));
  await Future<void>.delayed(const Duration(seconds: 5));
  return session.stop();
}
```

The recorder is constructed where the application chooses its
implementation; a test passes `FakeAudioRecorder()`. The whole
example is
[example/tom_media_capture_example.dart](example/tom_media_capture_example.dart).

## Documentation

- [doc/capture_guide.md](doc/capture_guide.md): the contract of the
  recorders and sessions, for applications and for implementations.
- [doc/api/api_summary_index.md](doc/api/api_summary_index.md): the API
  summary.

## License

BSD 3-Clause. See [LICENSE](LICENSE).
