# tom_media_capture_camera

> **Attribution.** The Tom Framework is developed by Peter Nicolai Alexis Kyaw.
> These packages are BSD-3-Clause licensed.

Video recording with sound for the Tom media packages over the
[`camera`](https://pub.dev/packages/camera) plugin on iOS, Android and the
web, and over [`camera_desktop`](https://pub.dev/packages/camera_desktop)
behind the same API on macOS, Windows and Linux. `CameraVideoRecorder`
implements `tom_media_capture`'s `MediaVideoRecorder`; `MediaCameraPreview`
shows the camera's picture.

## Features

- **Sizes named in pixels.** `VideoRecordingSettings(width: 1920,
  height: 1080)` is mapped to the nearest preset (`presetFor`), and the
  recording says the size it has: the same preset is a different picture on
  different platforms.
- **A waiting state for the first start.** A camera's first start can take
  seconds (six on a Mac the first time). `open` and `start` report it to
  `onProgress`; `MediaCameraPreview` shows a progress indicator until the
  camera runs.
- **Preview first, then record.** `open` gives an `OpenedCamera` whose
  preview is on screen; `record()` records from it, as often as wanted.
  `start` opens and records in one step and closes the camera at the end.
- **The recording as a `MediaSource`.** An MP4 file with H.264 and AAC; in
  the browser a WebM blob (VP9 and Opus) as a `blob:` URL. The duration,
  size and sound are read back from an MP4's header.
- **Unavailable, not failing.** No camera, or a Linux without GStreamer's
  plug-ins, gives an unavailable capability with a reason and a code.
- **Permission** learned by opening a camera (the plugins have no question
  for it), with a time limit of its own; a refusal for now and for good are
  told apart.
- **A failing camera** (unplugged, taken) ends the session with the reason
  in `ended` and keeps what was recorded.
- **What cannot be done says so:** pausing on the desktops (`camera_desktop`
  cannot), choosing a microphone (the plugins record from the default one).

## Installation

Add it from pub.dev:

```yaml
dependencies:
  tom_media_capture_camera: ^0.2.0
```

Inside the Tom workspace the packages are taken by path (`path: ../tom_media_capture_camera`).

What the platforms need in the application:

| Platform | Needs |
| --- | --- |
| macOS | `com.apple.security.device.camera` and `com.apple.security.device.audio-input` in both entitlement files; `NSCameraUsageDescription` and `NSMicrophoneUsageDescription` in `Info.plist` |
| iOS | `NSCameraUsageDescription` and `NSMicrophoneUsageDescription` in `Info.plist` |
| Android | the `CAMERA` and `RECORD_AUDIO` permissions |
| Linux | GStreamer 1.0 with its base and good plug-ins |
| Windows, web | nothing |

## Quick start

```dart
import 'package:tom_media_capture_camera/io.dart'; // web.dart in a browser

final recorder = CameraVideoRecorder(
  readBack: readRecordingFile,
  discard: deleteRecordingFile,
);

Future<MediaRecording?> recordThreeSeconds() async {
  final can = await recorder.capabilities();
  if (!can.available) return null;
  final camera = await recorder.open(
    const VideoRecordingSettings(width: 1280, height: 720),
    onProgress: (p) => print(p.note),
  );
  // On screen meanwhile: MediaCameraPreview(camera: camera)
  final session = await camera.record();
  await Future<void>.delayed(const Duration(seconds: 3));
  final recording = await session.stop(); // .width, .height as recorded
  await camera.close();
  return recording;
}
```

The example application ([example/](example/)) shows the preview with its
waiting state, the camera to choose and the record button, and has a check
that records three seconds.

## Verified

The example's check recorded three seconds with the preview on screen on
2026-11-30:

| Platform | Machine | Recorded |
| --- | --- | --- |
| macOS 15.7 | mbp, FaceTime HD camera | MP4, 1280×720, AAC stereo |
| Windows | legiondary01, integrated camera | MP4, 1280×720, AAC mono |
| Android 13 | emulator on mbp, virtual camera | MP4, 1280×720 |
| Web | Chrome with its fake camera | WebM blob, 1280×720 |

The iOS simulator has no camera and bigbeast none either: iOS and Linux are
checked by hand, with real phones and the permission dialogs.

## Documentation

- [doc/camera_guide.md](doc/camera_guide.md): sizes, opening and the
  preview, the recording per platform, permission, failures and testing.
- [doc/api/api_summary_index.md](doc/api/api_summary_index.md): the API
  summary.

## Licence check

Every package this one brings into an application, with its licence
(`flutter pub deps --no-dev`, the `LICENSE` file of each, 2026-11-30); none
is GPL, AGPL or LGPL:

| Package | Version | Licence |
| --- | --- | --- |
| `camera`, `camera_platform_interface`, `camera_android_camerax`, `camera_avfoundation`, `camera_web` | 0.12.2, 2.15.1, 0.7.6+3, 0.11.1, 0.3.6 | BSD-3-Clause |
| `camera_desktop` | 2.0.0 | MIT |
| `tom_media_capture`, `tom_media_model`, `tom_basics` | 0.1.1, 0.1.1, 3.4.0 | BSD-3-Clause |
| `material_ui`, `web`, `cross_file`, `flutter_plugin_android_lifecycle`, `plugin_platform_interface`, `stream_transform`, `async`, `characters`, `collection`, `crypto`, `fixnum`, `http`, `http_parser`, `meta`, `path`, `source_span`, `stack_trace`, `string_scanner`, `term_glyph`, `typed_data`, `vector_math`, `yaml_edit` | | BSD-3-Clause |
| `uuid`, `yaml` | 4.6.0, 3.1.4 | MIT |
| `material_color_utilities` | 0.13.0 | Apache-2.0 |

The plugins use each platform's own camera (AVFoundation, CameraX, Media
Foundation, the browser's `getUserMedia` and `MediaRecorder`). On Linux
`camera_desktop` links the system's GStreamer, which the distribution
installs; nothing of it is bundled. `camera_windows` is left out: it
registers for Windows like `camera_desktop`, and the two cannot be in one
build.

## License

BSD 3-Clause. See [LICENSE](LICENSE).
