# Changelog

## 0.2.1

- `lib/` formatted with the Dart 3.14 formatter (pub.dev's static-analysis points).

## 0.2.0

- Flutter 3.50 and Dart 3.14: the floors are `sdk: ^3.14.0` and `flutter: ">=3.50.0"`.

## 0.1.1

On Linux, a sound server that does not answer (`pactl` or `parecord`
refused, as over SSH without a desktop session) is reported as such, not as
`parecord` missing; a program is called missing only when it could not be
started, and one that ran and failed is a `MediaFailed` with its output.

## 0.1.0

Audio recording over `record` on macOS, Windows, Linux, iOS, Android and the
web: `RecordAudioRecorder` with formats tested by starting, the format as
recorded read back from the file, WAV written from the sample stream (so
Linux records WAV without `ffmpeg`), permission with a time limit, pause and
resume, interruptions, levels and the raw samples; `IoRecordHost` and
`WebRecordHost`; `FakeRecordBackend` and `MemoryRecordHost` in `testing.dart`.
