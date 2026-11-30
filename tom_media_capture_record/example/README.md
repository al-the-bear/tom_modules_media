# tom_media_capture_record example

Records sound with `tom_media_capture_record`: a screen with the microphone
and the format to choose, a level meter and the record button.

```sh
flutter run -d macos                       # the screen
flutter run -d chrome --dart-define=CHECK=true   # records every format, prints RECORD_CHECK {json}
flutter test integration_test -d macos     # the same check as a test
```

The platform folders carry what recording needs: the microphone
entitlement and usage text on macOS, the usage text on iOS, the
`RECORD_AUDIO` permission on Android.
