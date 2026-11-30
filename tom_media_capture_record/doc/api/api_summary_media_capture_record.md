# Tom Media Capture Record API Reference: Media Capture Record Module

## Table of Contents

- [Overview](#overview)
- [Class Hierarchy](#class-hierarchy)
- [Classes](#classes)
- [Enums](#enums)
- [Global Functions and Constants](#global-functions-and-constants)
- [Testing](#testing)

## Overview

The media capture record module records sound with the `record` plugin on
macOS, Windows, Linux, iOS, Android and the web. `RecordAudioRecorder`
implements `MediaAudioRecorder`; a `RecordHost` covers what `record` does
not (files, installed programs, the WAV, reading a recording back), with
`IoRecordHost` in `io.dart` and `WebRecordHost` in `web.dart`. WAV is written
by the module from the raw samples.

## Class Hierarchy

```text
MediaAudioRecorder (tom_media_capture)
└── RecordAudioRecorder

RecordBackend (interface)
├── PluginRecordBackend
└── FakeRecordBackend (testing.dart)

RecordHost (interface)
├── IoRecordHost (io.dart)
├── WebRecordHost (web.dart)
└── MemoryRecordHost (testing.dart)

WavSink (interface)
├── MemoryWavSink
└── FileWavSink (io.dart)

io.dart also exports FileMediaByteReader from tom_media_model.

Pcm16Framer
```

## Classes

### RecordAudioRecorder

Records sound with `record`. Implements `MediaAudioRecorder`.

| Constructor | Description |
| --- | --- |
| `RecordAudioRecorder` | `host` required; `backend` (default `PluginRecordBackend`), `platform` (default the current one), `levelInterval` (100 ms). |

| Property | Type | Description |
| --- | --- | --- |
| `levelInterval` | `Duration` | How often a session reports the level. |

| Method | Returns | Description |
| --- | --- | --- |
| `permission` | `Future<MediaPermissionState>` | `notApplicable` on Windows and Linux; asking ends after `timeout`. |
| `devices` | `Future<List<MediaDevice>>` | The microphones. |
| `capabilities` | `Future<AudioRecorderCapabilities>` | The formats seen to start, and what would have to be installed. |
| `start` | `Future<AudioRecordingSession>` | Starts recording; throws a `MediaException`. |
| `dispose` | `Future<void>` | Cancels an open session and releases the plugin. |

### RecordBackend

What the recorder asks of `record`; a test stands in for it.

| Method | Returns | Description |
| --- | --- | --- |
| `hasPermission` | `Future<bool>` | Whether recording is allowed; `request` asks. |
| `listInputDevices` | `Future<List<InputDevice>>` | The microphones. |
| `isEncoderSupported` | `Future<bool>` | What the platform claims for an encoder. |
| `start` | `Future<void>` | Starts recording into a file. |
| `startStream` | `Future<Stream<Uint8List>>` | Starts recording into raw bytes. |
| `stop` | `Future<String?>` | Ends the take; gives its file or blob URL. |
| `cancel` | `Future<void>` | Ends the take and deletes it. |
| `pause` | `Future<void>` | Holds the take. |
| `resume` | `Future<void>` | Goes on. |
| `onStateChanged` | `Stream<RecordState>` | The take's states. |
| `onStopped` | `Stream<RecordStop>` | Why each take ended. |
| `onAmplitudeChanged` | `Stream<Amplitude>` | The level, every `interval`. |
| `setOnConfigChanged` | `Future<void>` | Told when the platform adjusts the configuration. |
| `dispose` | `Future<void>` | Releases the plugin. |

### PluginRecordBackend

The real platform: `record`'s `AudioRecorder`. Implements `RecordBackend`.

| Constructor | Description |
| --- | --- |
| `PluginRecordBackend` | An `AudioRecorder` may be given. |

### RecordHost

What the recorder needs beyond `record`.

| Method | Returns | Description |
| --- | --- | --- |
| `newRecordingPath` | `Future<String?>` | A new path for a recording; null in the browser. |
| `missingPrograms` | `Future<List<String>>` | The programs the platform's recording needs that are missing. |
| `openWav` | `Future<WavSink>` | A WAV to write, at a path or in memory. |
| `reader` | `Future<MediaByteReader?>` | The bytes of a recording, to read its header back. |
| `delete` | `Future<void>` | Deletes a recording. |

### IoRecordHost

`io.dart`. Recordings are files in a folder; on Linux the programs are
looked for on the `PATH`. Implements `RecordHost`.

| Constructor | Description |
| --- | --- |
| `IoRecordHost` | `folder` required; `environment` (default the process's). |

| Property | Type | Description |
| --- | --- | --- |
| `folder` | `String` | Where recordings are written. |

| Method | Returns | Description |
| --- | --- | --- |
| `isOnPath` | `bool` | Whether a program is in a folder of the `PATH`. |

### WebRecordHost

`web.dart`. Recordings are blobs; a WAV is held in memory; a recording is
read back by fetching its blob URL. Implements `RecordHost`.

| Constructor | Description |
| --- | --- |
| `WebRecordHost` | No arguments. |

### WavSink

A WAV being written; the header is written at the end.

| Method | Returns | Description |
| --- | --- | --- |
| `add` | `void` | Appends 16-bit little-endian samples. |
| `close` | `Future<MediaSource>` | Writes the header for a format and gives the recording. |
| `discard` | `Future<void>` | Closes and deletes what was written. |

### MemoryWavSink

A WAV held in memory. Implements `WavSink`.

| Constructor | Description |
| --- | --- |
| `MemoryWavSink` | `name` (default `recording.wav`). |

| Property | Type | Description |
| --- | --- | --- |
| `name` | `String` | The name the source carries. |
| `length` | `int` | The bytes of sound written so far. |

### FileWavSink

`io.dart`. A WAV written to a file as the sound arrives. Implements
`WavSink`.

| Constructor | Description |
| --- | --- |
| `FileWavSink.open` | Static: opens a path for writing. |

| Property | Type | Description |
| --- | --- | --- |
| `path` | `String` | The file. |

### Pcm16Framer

Cuts 16-bit bytes into chunks of whole frames.

| Constructor | Description |
| --- | --- |
| `Pcm16Framer` | The format of the bytes. |

| Property | Type | Description |
| --- | --- | --- |
| `format` | `PcmFormat` | The format; follows a platform's adjustment. |
| `frames` | `int` | The frames passed on. |
| `duration` | `Duration` | Their time. |

| Method | Returns | Description |
| --- | --- | --- |
| `add` | `AudioChunk?` | The whole frames arrived, starting where the last chunk ended; null under one frame. |

## Enums

### RecorderPlatform

| Value | Description |
| --- | --- |
| `macos`, `ios`, `android`, `windows`, `linux`, `web` | The platforms `record` records on. |

| Property | Type | Description |
| --- | --- | --- |
| `current` | `RecorderPlatform?` | Static: this platform; null on one not known. |
| `asksPermission` | `bool` | False on Windows and Linux. |
| `compressedCandidates` | `List<AudioFileFormat>` | The compressed formats tried here. |

## Global Functions and Constants

| Function | Returns | Description |
| --- | --- | --- |
| `wavHeader(PcmFormat format, int dataBytes)` | `Uint8List` | The 44 bytes that open a 16-bit WAV. |
| `peakDbfs(AudioChunk chunk)` | `double` | The loudest sample in dBFS; the floor for silence. |

## Testing

`package:tom_media_capture_record/testing.dart`.

### FakeRecordBackend

Stands in for `record`. Implements `RecordBackend`.

| Constructor | Description |
| --- | --- |
| `FakeRecordBackend` | `host`, `granted`, `grantOnRequest`, `devices`, `claimed`, `failing`, `fileContent`. |

| Property | Type | Description |
| --- | --- | --- |
| `host` | `MemoryRecordHost?` | Where a file take is written at its end. |
| `granted` | `bool` | Whether recording is allowed. |
| `grantOnRequest` | `bool?` | What a request answers; null never answers. |
| `deviceList` | `List<InputDevice>` | The microphones. |
| `claimed` | `Set<AudioEncoder>` | What `isEncoderSupported` says yes to. |
| `failing` | `Set<AudioEncoder>` | Claimed encoders that fail to start. |
| `fileContent` | `Map<AudioEncoder, Uint8List>` | What a file take holds. |
| `startError` | `Object?` | What the next start throws, once. |
| `calls` | `List<String>` | The calls made. |
| `lastConfig` | `RecordConfig?` | The configuration of the last start. |
| `disposed` | `bool` | Whether `dispose` was called. |

| Method | Returns | Description |
| --- | --- | --- |
| `emitBytes` | `void` | Raw bytes to a stream take. |
| `emitAmplitude` | `void` | A level. |
| `adjustConfig` | `void` | The platform adjusting the configuration. |
| `emitState` | `void` | The system pausing or resuming. |
| `endBySystem` | `Future<void>` | The system ending the take. |

### MemoryRecordHost

Keeps files in memory. Implements `RecordHost`.

| Constructor | Description |
| --- | --- |
| `MemoryRecordHost` | `missing` (programs), `browser` (no paths). |

| Property | Type | Description |
| --- | --- | --- |
| `missing` | `List<String>` | What `missingPrograms` answers. |
| `browser` | `bool` | Whether recordings are blobs. |
| `files` | `Map<String, Uint8List>` | The files written. |
