# Tom Media Extract Platform API Reference: Media Extract Platform Module

## Table of Contents

- [Overview](#overview)
- [Class Hierarchy](#class-hierarchy)
- [Classes](#classes)
- [Records](#records)
- [Global Functions and Constants](#global-functions-and-constants)
- [Testing](#testing)

## Overview

The media extract platform module takes sound and still frames out of media
files over each platform's own decoders, on macOS, iOS, Android, Windows,
Linux and the web. `PlatformMediaExtractor` implements `MediaExtractor`; an
`ExtractBackend` does the decoding: `ChannelExtractBackend` over the native
code on five platforms, `WebExtractBackend` in the browser. `PcmConverter`
mixes and resamples the decoded sound to the format asked for, exact to the
sample, and places it by the codec's lead-in and frame grid.

## Class Hierarchy

```text
MediaExtractor (tom_media_extract)
└── PlatformMediaExtractor

ExtractBackend (interface)
├── ChannelExtractBackend
├── WebExtractBackend (registered in the browser)
└── FakeExtractBackend (testing.dart)

PcmConverter

TomMediaExtractPlatformIo (registration on Android, iOS, Linux, macOS, Windows)
TomMediaExtractPlatformWeb (registration in the browser)
```

## Classes

### PlatformMediaExtractor

Sound and frames over an `ExtractBackend`. Implements `MediaExtractor`.

| Constructor | Description |
| --- | --- |
| `PlatformMediaExtractor` | `backend` (default `defaultBackend`), `blockFrames` (frames asked of the platform per read; default one second). |

| Property | Type | Description |
| --- | --- | --- |
| `defaultBackend` | `ExtractBackend` | Static: the backend a new extractor takes; the platform's registration sets it. |
| `preroll` | `Duration` | Static const: how far before a range the sound is read (200 ms). |
| `blockFrames` | `int?` | Frames asked of the platform per read. |

| Method | Returns | Description |
| --- | --- | --- |
| `capabilities` | `Future<ExtractorCapabilities>` | Sound, frames, whether long media stream, what is missing for some files. |
| `info` | `Future<MediaInfo>` | The media's facts. |
| `audio` | `Stream<AudioChunk>` | Sound at a `PcmFormat`, from `start` for `duration`, with progress and cancellation. |
| `audioToWav` | `Future<MediaSource>` | Sound written to a WAV file at `path`; in a browser the WAV as bytes. |
| `frame` | `Future<MediaFrame>` | The frame at a time, exact or a key frame (the one before, or the nearest where the platform seeks so), scaled to `maxWidth`. |
| `frames` | `Stream<MediaFrame>` | Frames at several times with one reader. |
| `thumbnails` | `Future<List<MediaFrame>>` | Evenly spaced frames with one reader. |
| `dispose` | `Future<void>` | Refuses further calls. |

### ExtractBackend

What the extractor asks of the platform; a test stands in for it.

| Property | Type | Description |
| --- | --- | --- |
| `hasFiles` | `bool` | Whether the platform has files (false in the browser). |

| Method | Returns | Description |
| --- | --- | --- |
| `capabilities` | `Future<BackendCapabilities>` | What is missing for some files, and whether long media stream. |
| `locate` | `Future<String>` | Where the platform reads a source: a path, a URL, bytes staged. |
| `info` | `Future<Map<String, Object?>>` | The platform's facts of the media. |
| `audioOpen` | `Future<AudioOpened>` | Opens the sound at, or a little before, a start. |
| `audioRead` | `Future<AudioBlock?>` | The next decoded block; null at the end. |
| `audioClose` | `Future<void>` | Closes a sound reader. |
| `framesOpen` | `Future<int>` | Opens a frame reader. |
| `frameAt` | `Future<FrameRead>` | A frame, exact or a key frame. |
| `framesClose` | `Future<void>` | Closes a frame reader. |
| `wavOpen` | `Future<int>` | Opens a WAV file to write. |
| `wavWrite` | `Future<void>` | Appends 16-bit samples. |
| `wavClose` | `Future<int>` | Writes the header; gives the file's size. |

### ChannelExtractBackend

The native code behind the method channel `tom_media_extract_platform`.
Implements `ExtractBackend`.

| Constructor | Description |
| --- | --- |
| `ChannelExtractBackend` | `fileReader` (reads a device file to find the sound's lead-in and codec grid), `channel`. |

| Property | Type | Description |
| --- | --- | --- |
| `fileReader` | `MediaByteReader? Function(String path)?` | Reads a file of the device piece by piece; given by `TomMediaExtractPlatformIo`. |

### WebExtractBackend

`src/web/web_plugin.dart`, registered in the browser. Sound through
WebCodecs over this package's demuxers, read from the file's Blob in
pieces, or through Web Audio for files up to `wholeDecodeLimit`; frames
from a `<video>` element. Implements `ExtractBackend`.

| Constructor | Description |
| --- | --- |
| `WebExtractBackend` | `wholeDecodeLimit` (default 10 minutes). |

| Property | Type | Description |
| --- | --- | --- |
| `wholeDecodeLimit` | `Duration` | The longest file decoded whole when it cannot be read in pieces. |

### PcmConverter

Mixes and resamples decoded blocks to a `PcmFormat`, placing them by
their positions on the codec's grid.

| Constructor | Description |
| --- | --- |
| `PcmConverter` | `sourceRate`, `sourceChannels`, `target` required; `firstFrame`, `granule`, `leadIn`, `halfWidth` (8). |

| Property | Type | Description |
| --- | --- | --- |
| `sourceRate` | `int` | The decoded rate. |
| `sourceChannels` | `int` | The decoded channels. |
| `target` | `PcmFormat` | The format given out. |
| `firstFrame` | `int` | The first output frame, at the target rate. |
| `granule` | `int?` | The codec's frame length in source frames. |
| `leadIn` | `int` | Source frames before the media starts; the grid starts there. |
| `halfWidth` | `int` | Half the filter's length in zero crossings. |
| `nextFrame` | `int` | The next output frame to be computed. |

| Method | Returns | Description |
| --- | --- | --- |
| `add` | `ConvertedBlock?` | Adds a decoded block at its position; the output frames now computable. |
| `finish` | `ConvertedBlock?` | Ends the input; the output frames up to its end. |

### TomMediaExtractPlatformIo

`src/io/io_plugin.dart`, registered on Android, iOS, Linux, macOS and
Windows: sets `defaultBackend` to a `ChannelExtractBackend` with a reader of
the device's files.

| Method | Returns | Description |
| --- | --- | --- |
| `registerWith` | `void` | Static. |

### TomMediaExtractPlatformWeb

`src/web/web_plugin.dart`, registered in the browser: sets `defaultBackend`
to a `WebExtractBackend`.

| Method | Returns | Description |
| --- | --- | --- |
| `registerWith` | `void` | Static; takes the plugin registrar. |

## Records

| Record | Fields | Description |
| --- | --- | --- |
| `AudioOpened` | `handle`, `sampleRate`, `channels`, `granule`, `leadIn`, `end` | An open sound reader: its format, the codec's frame length, the lead-in, the frame the sound ends at where the file states it. |
| `AudioBlock` | `position`, `samples` | A decoded block: its first frame's index from the start of the media, interleaved floats. |
| `FrameRead` | `bytes`, `width`, `height`, `time` | A frame as the platform gives it. |
| `BackendCapabilities` | `requirements`, `streamsLongMedia`, `unavailable` | What is missing for some files; whether long media stream; why nothing is. |
| `ConvertedBlock` | `first`, `samples` | Output frames from `first`. |

## Global Functions and Constants

| Name | Returns | Description |
| --- | --- | --- |
| `mapPlatformError` | `MediaException` | A platform's error code (`unsupported`, `notFound`, `tooLong`, `failed`) as a typed error. |
| `mediaInfoOf` | `MediaInfo` | A platform's facts as `MediaInfo`. |
| `wavHeader` | `Uint8List` | The 44-byte header of a 16-bit WAV. |

## Testing

`testing.dart` exports `FakeExtractBackend`.

### FakeExtractBackend

Decodes a scripted tone in packets and pictures whose number is the frame's.
Implements `ExtractBackend`.

| Constructor | Description |
| --- | --- |
| `FakeExtractBackend` | `sampleRate` (44100), `channels` (2), `frequency` (440), `amplitude` (0.5), `duration` (10 s), `packetFrames` (1024), `frameRate` (30), `keyInterval` (2 s), `convertsRate`, `hasFiles` (true), `requirements`, `unavailable`, `statedEnd` (where the file says the sound ends; the decoder runs on to `duration`). |

| Property | Type | Description |
| --- | --- | --- |
| `unsupported` | `Map<String, String>` | Locations the platform refuses, with the reason. |
| `calls` | `List<String>` | The calls made, by name. |
| `files` | `Map<String, Uint8List>` | The WAV files written, by path. |
| `open` | `Set<int>` | Handles still open. |
