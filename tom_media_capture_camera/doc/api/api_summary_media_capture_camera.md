# Tom Media Capture Camera API Reference: Media Capture Camera Module

## Table of Contents

- [Overview](#overview)
- [Class Hierarchy](#class-hierarchy)
- [Classes](#classes)
- [Enums](#enums)
- [Global Functions and Constants](#global-functions-and-constants)
- [Testing](#testing)

## Overview

The media capture camera module records video with sound through `camera`
on iOS, Android and the web and through `camera_desktop` behind the same API
on macOS, Windows and Linux. `CameraVideoRecorder` implements
`MediaVideoRecorder`; `OpenedCamera` is a running camera whose preview
`MediaCameraPreview` shows.

## Class Hierarchy

```text
MediaVideoRecorder (tom_media_capture)
└── CameraVideoRecorder

RecordingSession (tom_media_capture)
└── CameraRecordingSession

OpenedCamera

CameraBackend (interface)
├── PluginCameraBackend
└── FakeCameraBackend (testing.dart)

CameraDriver (interface, Listenable)
└── FakeCameraDriver (testing.dart)

StatelessWidget
└── MediaCameraPreview
```

## Classes

### CameraVideoRecorder

Records video through the camera plugins. Implements `MediaVideoRecorder`.

| Constructor | Description |
| --- | --- |
| `CameraVideoRecorder` | `backend` (default `PluginCameraBackend`), `readBack`, `discard`, `platform`, `openTimeout` (60 s). |

| Property | Type | Description |
| --- | --- | --- |
| `openTimeout` | `Duration` | How long a camera may take to open. |

| Method | Returns | Description |
| --- | --- | --- |
| `permission` | `Future<MediaPermissionState>` | Learned by opening a camera; `notApplicable` on Windows and Linux. |
| `devices` | `Future<List<MediaDevice>>` | The cameras, with names to show. |
| `capabilities` | `Future<VideoRecorderCapabilities>` | Whether a camera is there, the media type, pause. |
| `open` | `Future<OpenedCamera>` | Opens a camera for its preview; `onProgress` told while it starts. |
| `start` | `Future<CameraRecordingSession>` | Opens a camera and records; the camera closes at the end. |
| `dispose` | `Future<void>` | Closes every open camera. |

### OpenedCamera

A running camera.

| Property | Type | Description |
| --- | --- | --- |
| `device` | `MediaDevice` | The camera. |
| `settings` | `VideoRecordingSettings` | What was asked for. |
| `isOpen` | `bool` | Whether it still runs. |
| `pictureSize` | `Size?` | The size of the picture. |

| Method | Returns | Description |
| --- | --- | --- |
| `buildPreview` | `Widget` | The live picture. |
| `record` | `Future<CameraRecordingSession>` | Starts recording; one at a time. |
| `close` | `Future<void>` | Stops the camera; a running recording is thrown away. |

### CameraRecordingSession

A video being recorded. Implements `RecordingSession`.

| Property | Type | Description |
| --- | --- | --- |
| `camera` | `OpenedCamera` | The camera recorded from. |
| `state` | `RecordingState` | The state. |
| `elapsed` | `Duration` | The time recorded. |
| `levels` | `Stream<AudioLevel>` | Empty: the plugins report no level. |
| `ended` | `Future<RecordingEnd>` | How the session ended. |

| Method | Returns | Description |
| --- | --- | --- |
| `pause` | `Future<void>` | `MediaUnavailable` on the desktops. |
| `resume` | `Future<void>` | Goes on. |
| `stop` | `Future<MediaRecording>` | Ends the recording and gives it. |
| `cancel` | `Future<void>` | Ends it and discards the file. |

### MediaCameraPreview

The camera's picture, and a waiting state while there is no camera.

| Constructor | Description |
| --- | --- |
| `MediaCameraPreview` | `camera` (null while opening), `waiting`, `waitingLabel`. |

| Property | Type | Description |
| --- | --- | --- |
| `camera` | `OpenedCamera?` | The camera. |
| `waiting` | `Widget?` | Shown while there is no camera. |
| `waitingLabel` | `String` | Under the progress indicator. |

### CameraBackend

What the recorder asks of the plugins.

| Method | Returns | Description |
| --- | --- | --- |
| `availableCameras` | `Future<List<CameraDescription>>` | The cameras. |
| `create` | `CameraDriver` | A camera at a preset, with sound or without. |

### PluginCameraBackend

The real plugins. Implements `CameraBackend`.

| Constructor | Description |
| --- | --- |
| `PluginCameraBackend` | No arguments. |

### CameraDriver

One camera, as `CameraController` drives it. Implements `Listenable`.

| Property | Type | Description |
| --- | --- | --- |
| `isInitialized` | `bool` | Whether it runs. |
| `previewSize` | `Size?` | The picture's size. |
| `errorDescription` | `String?` | The last error. |

| Method | Returns | Description |
| --- | --- | --- |
| `initialize` | `Future<void>` | Opens the camera. |
| `startVideoRecording` | `Future<void>` | Starts recording. |
| `pauseVideoRecording` | `Future<void>` | Holds it. |
| `resumeVideoRecording` | `Future<void>` | Goes on. |
| `stopVideoRecording` | `Future<String>` | Ends it; gives the file or blob URL. |
| `buildPreview` | `Widget` | The live picture. |
| `dispose` | `Future<void>` | Releases the camera. |

## Enums

### VideoRecorderPlatform

| Value | Description |
| --- | --- |
| `macos`, `ios`, `android`, `windows`, `linux`, `web` | The platforms. |

| Property | Type | Description |
| --- | --- | --- |
| `current` | `VideoRecorderPlatform?` | Static: this platform. |
| `isDesktop` | `bool` | Whether `camera_desktop` records here. |
| `asksPermission` | `bool` | False on Windows and Linux. |
| `canPause` | `bool` | False on the desktops. |
| `mimeType` | `String` | `video/mp4`, `video/webm` in the browser. |

## Global Functions and Constants

| Function | Returns | Description |
| --- | --- | --- |
| `presetFor(int width, int height)` | `ResolutionPreset` | The preset nearest a size, by its shorter side. |
| `readRecordingFile(String path)` | `Future<MediaByteReader?>` | `io.dart`: the bytes of a recording file. |
| `deleteRecordingFile(String path)` | `Future<void>` | `io.dart`: deletes a recording file. |
| `releaseRecordingUrl(String url)` | `Future<void>` | `web.dart`: releases a recording's blob. |

| Typedef | Description |
| --- | --- |
| `MediaReadBack` | `Future<MediaByteReader?> Function(String location)`. |
| `MediaDiscard` | `Future<void> Function(String location)`. |

`io.dart` also exports `FileMediaByteReader` from `tom_media_model`.

## Testing

`package:tom_media_capture_camera/testing.dart`.

### FakeCameraBackend

Stands in for the plugins. Implements `CameraBackend`.

| Constructor | Description |
| --- | --- |
| `FakeCameraBackend` | `cameras` (default one, `defaultCamera`). |

| Property | Type | Description |
| --- | --- | --- |
| `defaultCamera` | `CameraDescription` | Static: the one camera a fake has by default. |
| `cameras` | `List<CameraDescription>` | The cameras listed. |
| `listError` | `Object?` | What listing throws, once. |
| `openError` | `Object?` | What the next open throws. |
| `openGate` | `Completer<void>?` | The next camera opens when this completes. |
| `pictureSize` | `Size` | The size the cameras deliver. |
| `recordingLocation` | `String` | What a stopped recording is. |
| `drivers` | `List<FakeCameraDriver>` | Every camera created. |

### FakeCameraDriver

One fake camera. Implements `CameraDriver`.

| Property | Type | Description |
| --- | --- | --- |
| `camera` | `CameraDescription` | The camera. |
| `preset` | `ResolutionPreset` | The preset asked. |
| `enableAudio` | `bool` | Whether sound was asked. |
| `fps` | `int?` | The frame rate asked. |
| `calls` | `List<String>` | The calls made. |

| Method | Returns | Description |
| --- | --- | --- |
| `fail` | `void` | The camera failing as the platform reports it. |
