# tom_media_extract_platform example

Sound and frames out of media files with `tom_media_extract_platform`: a
screen with a fixture's facts, its tone and a strip of thumbnails, and a
check over every fixture and two recordings.

```sh
flutter run -d macos                             # the screen
flutter test integration_test -d macos           # the check as a test
flutter run -d chrome --dart-define=CHECK=true   # the check, printing EXTRACT_CHECK {json} per file
flutter run -d chrome --release --dart-define=HOUR=hour.m4a   # a long file read whole: time, memory
```

With `HOUR` the file is a URL relative to the page in a browser (put it in
the served folder) and a path elsewhere; the result is printed as
`EXTRACT_HOUR {json}` (a release build in a browser prints it to the
browser's console), with the memory held before and at its peak: the
process's resident set natively, the script heap in Chrome (`memory` names
which).

The screen, the check and the long-file measurement are in
`tom_media_demo_kit` (`package:tom_media_demo_kit/extract.dart`), shared
with the demo application; `lib/main.dart` constructs the
`PlatformMediaExtractor` and passes it in. The fixtures
(`tom_media_demo_kit/assets/extract/`, see its README) carry their frame
number in the picture and a 440 Hz tone, so the check verifies the frame
and the sound it gets back.

The package on pub.dev leaves these recordings out to stay small; the example runs from the repository, [al-the-bear/tom_modules_media](https://github.com/al-the-bear/tom_modules_media).
