# tom_media_capture_camera example

Records video with `tom_media_capture_camera`: the camera's preview, with a
waiting state while the camera starts, the camera to choose and the record
button.

```sh
flutter run -d macos                             # the screen
flutter run -d chrome --dart-define=CHECK=true   # records three seconds, prints CAMERA_CHECK {json}
flutter test integration_test -d macos           # the same check as a test
```

The panel, the preview's waiting state and the check are
`tom_media_demo_kit`'s (`camera.dart`: `CameraRecorderPanel`,
`runCameraCheck`), which the demo application shares; this example keeps
only `lib/main.dart`, which wraps the plugin's `OpenedCamera` as the kit's
`OpenedVideoCamera`, and the recorder for its platform (`lib/recorder.dart`,
`recorder_io.dart`, `recorder_web.dart`).

The platform folders carry what recording needs: the camera and microphone
entitlements and usage texts on macOS, the usage texts on iOS, the `CAMERA`
and `RECORD_AUDIO` permissions on Android.
