# Changelog

## 0.2.0

- Flutter 3.50 and Dart 3.14: the widgets are built on `package:material_ui` instead of the Material library inside the Flutter SDK; the floors are `sdk: ^3.14.0` and `flutter: ">=3.50.0"`.

## 0.1.1

The pubspec declares the six platforms the package runs on. pub.dev worked
its platforms out from `camera` alone, which names Android, iOS and the
web, and did not list macOS, Windows and Linux, where `camera_desktop`
records. No change in code.

## 0.1.0

Video recording with sound over `camera`, with `camera_desktop` on macOS,
Windows and Linux: `CameraVideoRecorder` with sizes named in pixels, a camera
opened for its preview before recording (`OpenedCamera`), progress while the
camera starts, the recording read back from an MP4's header or handed back as
a WebM blob in the browser; `MediaCameraPreview` with a waiting state;
`FakeCameraBackend` in `testing.dart`.
