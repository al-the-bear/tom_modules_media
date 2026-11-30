# Changelog

## 0.1.1

A session says how it ended: `RecordingSession.ended`, `RecordingEnd` and
`RecordingEndReason`, with a system end (an interruption, a lost device, a
withdrawn permission) told apart from the application's own `stop` and
`cancel`; `FakeRecordingSession.endBySystem`.

## 0.1.0

The recording API: `MediaAudioRecorder` and `MediaVideoRecorder` with their
capabilities, permission states, devices and recording sessions, and fakes of
both in `testing.dart`.
