# Changelog

## 0.1.0

Audio recording over `record` on macOS, Windows, Linux, iOS, Android and the
web: `RecordAudioRecorder` with formats tested by starting, the format as
recorded read back from the file, WAV written from the sample stream (so
Linux records WAV without `ffmpeg`), permission with a time limit, pause and
resume, interruptions, levels and the raw samples; `IoRecordHost` and
`WebRecordHost`; `FakeRecordBackend` and `MemoryRecordHost` in `testing.dart`.
