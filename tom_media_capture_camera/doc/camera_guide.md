# Recording video with camera

How `CameraVideoRecorder` records on each platform. The contract it keeps
is `tom_media_capture`'s (its `capture_guide.md`); this guide says what this
implementation does within it.

## Construction

```dart
// A program with a file system.
import 'package:tom_media_capture_camera/io.dart';
final recorder = CameraVideoRecorder(
  readBack: readRecordingFile,     // reads an MP4's header back
  discard: deleteRecordingFile,    // deletes a recording thrown away
);

// The browser.
import 'package:tom_media_capture_camera/web.dart';
final recorder = CameraVideoRecorder(discard: releaseRecordingUrl);
```

## The plugins

| Platform | Plugin | Recording |
| --- | --- | --- |
| iOS | `camera` (AVFoundation) | MP4, H.264 and AAC |
| Android | `camera` (CameraX) | MP4, H.264 and AAC |
| macOS, Windows, Linux | `camera_desktop` behind `camera`'s API (AVFoundation, Media Foundation, GStreamer) | MP4, H.264 and AAC |
| Web | `camera` (`getUserMedia`, `MediaRecorder`) | WebM, VP9 and Opus, as a `blob:` URL |

`camera_windows` is not used: it registers for Windows like
`camera_desktop`, and the two cannot be in one build.

## Sizes

A size is asked in pixels and mapped to the nearest `camera` preset by its
shorter side (`presetFor`: up to 288 low, 480 medium, 720 high, 1080 very
high, 2160 ultra high, beyond that max). The recording says the size it
has: from the MP4's header where it is read back, else from the camera's
picture.

## Opening, the preview and the first start

`open(settings)` starts a camera and gives an `OpenedCamera`;
`MediaCameraPreview(camera: opened)` shows its picture and, while the camera
is `null` (being opened), a progress indicator. `onProgress` is told
`Starting the camera` and `The camera is running`. A camera's first start on
a Mac takes about six seconds, later ones one and a half; a camera that does
not start within `openTimeout` (60 s) is a `MediaFailed`.

`opened.record()` records, as often as wanted, one recording at a time;
`opened.close()` stops the camera. `start(settings)` opens and records in
one step and closes the camera when the recording ends.

## Permission

The plugins have no question for the permission: it is learned by opening
a camera. `permission(request: true)` opens the first camera at the lowest
preset, which shows the system's dialog, and closes it again;
`CameraAccessDenied` is `denied`, `…WithoutPrompt` and `…Restricted` (iOS)
`permanentlyDenied`. Windows and Linux answer `notApplicable`.

## What cannot be done

- **Pausing on the desktops:** `camera_desktop` refuses it; `capabilities()`
  says `pause: false` there and `pause()` throws `MediaUnavailable`.
- **Choosing a microphone:** the plugins record from the system's default
  one; settings naming a microphone are refused with `MediaUnsupported`.
- **Levels:** the plugins report none; `levels` stays empty.

## A failing camera

When the camera reports an error while recording (unplugged, taken by
another program, a withdrawn permission), the session stops the recording,
keeps the file where it can, and ends with `ended` saying `deviceLost`,
`interrupted`, `permissionRevoked` or `failed` with the plugin's words.

## Timing

A camera keeps recording while it starts and stops: on Android's CameraX up
to a second each, so a recording of three seconds held 3.7 to 4.4 seconds
in the emulator. The recording's duration is the file's.

## Testing

`package:tom_media_capture_camera/testing.dart` has `FakeCameraBackend` and
`FakeCameraDriver`, which stand in for the plugins (cameras, an open that
fails or waits, a camera that fails while recording). The example's
integration test records with the real plugins and the preview on screen.
