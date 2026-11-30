# Tom Media Capture API Reference: Media Capture Module

## Table of Contents

- [Overview](#overview)
- [Class Hierarchy](#class-hierarchy)
- [Classes](#classes)
- [Enums](#enums)
- [Testing](#testing)

## Overview

The media capture module provides the recording interfaces of the Tom media
packages: an audio recorder and a video recorder, what each can do here, the
state of the permission, and the session a recording runs in. It holds no
implementation. `testing.dart` adds fakes.

## Class Hierarchy

```text
MediaCapability (tom_media_model)
├── AudioRecorderCapabilities
└── VideoRecorderCapabilities

MediaRecorder (interface)
├── MediaAudioRecorder (interface)      ← FakeAudioRecorder
└── MediaVideoRecorder (interface)      ← FakeVideoRecorder

RecordingSession (interface)
└── AudioRecordingSession (interface)   ← FakeRecordingSession

RecordingEnd
```

## Classes

### MediaRecorder

What every recorder answers.

| Method | Returns | Description |
| --- | --- | --- |
| `permission` | `Future<MediaPermissionState>` | The permission; with `request` the user is asked, and an unanswered dialog ends after `timeout`. |
| `devices` | `Future<List<MediaDevice>>` | The devices to record from, the default first. |
| `dispose` | `Future<void>` | Releases the recorder; an open session is cancelled. |

### MediaAudioRecorder

Records sound from a microphone. Implements `MediaRecorder`.

| Method | Returns | Description |
| --- | --- | --- |
| `capabilities` | `Future<AudioRecorderCapabilities>` | What can be recorded here. |
| `start` | `Future<AudioRecordingSession>` | Starts recording with `AudioRecordingSettings`; throws a `MediaException`. |

### MediaVideoRecorder

Records video from a camera, with sound when asked. Implements
`MediaRecorder`.

| Method | Returns | Description |
| --- | --- | --- |
| `capabilities` | `Future<VideoRecorderCapabilities>` | What can be recorded here. |
| `start` | `Future<RecordingSession>` | Opens the camera and starts recording with `VideoRecordingSettings`; `onProgress` is told while the camera opens. |

### RecordingSession

A recording in progress.

| Property | Type | Description |
| --- | --- | --- |
| `state` | `RecordingState` | Recording, paused or stopped. |
| `elapsed` | `Duration` | The time recorded, pauses left out. |
| `levels` | `Stream<AudioLevel>` | The level about ten times a second; ends with the session. |
| `ended` | `Future<RecordingEnd>` | Completes when the session has ended: by `stop` or `cancel`, or by the system. |

| Method | Returns | Description |
| --- | --- | --- |
| `pause` | `Future<void>` | Holds the recording. |
| `resume` | `Future<void>` | Goes on. |
| `stop` | `Future<MediaRecording>` | Ends the recording and gives it; after a system end, what was kept. |
| `cancel` | `Future<void>` | Ends the recording and deletes it. |

### AudioRecordingSession

An audio recording in progress. Implements `RecordingSession`.

| Property | Type | Description |
| --- | --- | --- |
| `samples` | `Stream<AudioChunk>` | The raw samples while recording, in the device's format. |

### RecordingEnd

How a session ended, and in words why when the system ended it.

| Constructor | Description |
| --- | --- |
| `RecordingEnd` | `reason` and an optional `message`. |

| Property | Type | Description |
| --- | --- | --- |
| `reason` | `RecordingEndReason` | Why the session ended. |
| `message` | `String?` | The platform's own words. |
| `bySystem` | `bool` | Whether the session ended without the application asking. |

### AudioRecorderCapabilities

What an audio recorder offers here. Extends `MediaCapability`.

| Constructor | Description |
| --- | --- |
| `AudioRecorderCapabilities.available` | `formats` required; `pause`, `sampleStream` default true. |
| `AudioRecorderCapabilities.unavailable` | A reason in words and a code; nothing is offered. |

| Property | Type | Description |
| --- | --- | --- |
| `formats` | `List<AudioFileFormat>` | The formats that were seen to start. |
| `pause` | `bool` | Whether a recording can be paused. |
| `sampleStream` | `bool` | Whether raw samples can be had while recording. |
| `requirements` | `List<String>` | What has to be installed for more. |

| Method | Returns | Description |
| --- | --- | --- |
| `toJson` | `JsonMap` | The JSON form. |

### VideoRecorderCapabilities

What a video recorder offers here. Extends `MediaCapability`.

| Constructor | Description |
| --- | --- |
| `VideoRecorderCapabilities.available` | `mimeType` required; `pause` default true. |
| `VideoRecorderCapabilities.unavailable` | A reason in words and a code. |

| Property | Type | Description |
| --- | --- | --- |
| `mimeType` | `String?` | The type recordings come in. |
| `pause` | `bool` | Whether a recording can be paused. |
| `requirements` | `List<String>` | What has to be installed. |

| Method | Returns | Description |
| --- | --- | --- |
| `toJson` | `JsonMap` | The JSON form. |

## Enums

### MediaPermissionState

| Value | Description |
| --- | --- |
| `granted` | Recording is allowed. |
| `notDetermined` | Not asked yet. |
| `denied` | Refused; asking again may show the dialog. |
| `permanentlyDenied` | Refused for good; only the system's settings change it. |
| `notApplicable` | The platform has no such permission. |

| Property | Type | Description |
| --- | --- | --- |
| `allowsRecording` | `bool` | True for `granted` and `notApplicable`. |

### RecordingState

| Value | Description |
| --- | --- |
| `recording` | Recording. |
| `paused` | Held. |
| `stopped` | Ended by `stop` or `cancel`, or by the system. |

### RecordingEndReason

| Value | Description |
| --- | --- |
| `stopped` | `stop` was called. |
| `cancelled` | `cancel` was called; nothing was kept. |
| `interrupted` | The system took the device: a call, another program, the background. |
| `deviceLost` | The device went away and no other took its place. |
| `permissionRevoked` | The permission was withdrawn while recording. |
| `failed` | The platform failed. |

## Testing

`package:tom_media_capture/testing.dart`.

### FakeRecordingSession

A session a test drives. Implements `AudioRecordingSession`.

| Constructor | Description |
| --- | --- |
| `FakeRecordingSession` | `recording` (what `stop` gives) and `canPause`. |

| Property | Type | Description |
| --- | --- | --- |
| `recording` | `MediaRecording` | What `stop` gives. |
| `canPause` | `bool` | Whether `pause` works. |
| `calls` | `List<String>` | The calls made: `pause`, `resume`, `stop`, `cancel`. |
| `state` | `RecordingState` | The state. |
| `elapsed` | `Duration` | Follows the last level emitted. |
| `levels` | `Stream<AudioLevel>` | What `emitLevel` feeds. |
| `samples` | `Stream<AudioChunk>` | What `emitSamples` feeds. |
| `ended` | `Future<RecordingEnd>` | How the session ended. |

| Method | Returns | Description |
| --- | --- | --- |
| `emitLevel` | `void` | A level as the microphone would report it. |
| `emitSamples` | `void` | A chunk as the microphone would deliver it. |
| `endBySystem` | `Future<void>` | Ends the session as the system would; `stop` then gives `recording`. |
| `pause` | `Future<void>` | As the interface. |
| `resume` | `Future<void>` | As the interface. |
| `stop` | `Future<MediaRecording>` | As the interface. |
| `cancel` | `Future<void>` | As the interface. |

### FakeAudioRecorder

An audio recorder for tests. Implements `MediaAudioRecorder`.

| Constructor | Description |
| --- | --- |
| `FakeAudioRecorder` | `capability`, `permissionState`, `devices`; by default AAC-LC and WAV, granted, one microphone. |

| Property | Type | Description |
| --- | --- | --- |
| `capability` | `AudioRecorderCapabilities` | What `capabilities` answers. |
| `permissionState` | `MediaPermissionState` | What `permission` answers. |
| `permissionAfterRequest` | `MediaPermissionState` | What a request turns `notDetermined` into. |
| `deviceList` | `List<MediaDevice>` | What `devices` answers. |
| `started` | `List<AudioRecordingSettings>` | The settings of every start. |
| `sessions` | `List<FakeRecordingSession>` | The sessions started. |
| `disposed` | `bool` | Whether `dispose` was called. |
| `defaultMicrophone` | `MediaDevice` | Static: the one microphone a fake has by default. |

| Method | Returns | Description |
| --- | --- | --- |
| `capabilities` | `Future<AudioRecorderCapabilities>` | As the interface. |
| `permission` | `Future<MediaPermissionState>` | As the interface. |
| `devices` | `Future<List<MediaDevice>>` | As the interface. |
| `start` | `Future<AudioRecordingSession>` | As the interface, refusing as an implementation would. |
| `dispose` | `Future<void>` | As the interface. |

### FakeVideoRecorder

A video recorder for tests. Implements `MediaVideoRecorder`.

| Constructor | Description |
| --- | --- |
| `FakeVideoRecorder` | `capability`, `permissionState`, `devices`; by default MP4, granted, one camera. |

| Property | Type | Description |
| --- | --- | --- |
| `capability` | `VideoRecorderCapabilities` | What `capabilities` answers. |
| `permissionState` | `MediaPermissionState` | What `permission` answers. |
| `permissionAfterRequest` | `MediaPermissionState` | What a request turns `notDetermined` into. |
| `deviceList` | `List<MediaDevice>` | What `devices` answers. |
| `started` | `List<VideoRecordingSettings>` | The settings of every start. |
| `sessions` | `List<FakeRecordingSession>` | The sessions started. |
| `disposed` | `bool` | Whether `dispose` was called. |
| `defaultCamera` | `MediaDevice` | Static: the one camera a fake has by default. |

| Method | Returns | Description |
| --- | --- | --- |
| `capabilities` | `Future<VideoRecorderCapabilities>` | As the interface. |
| `permission` | `Future<MediaPermissionState>` | As the interface. |
| `devices` | `Future<List<MediaDevice>>` | As the interface. |
| `start` | `Future<RecordingSession>` | As the interface. |
| `dispose` | `Future<void>` | As the interface. |
