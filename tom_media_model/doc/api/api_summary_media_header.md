# Tom Media Model API Reference: Media Header Module

## Table of Contents

- [Overview](#overview)
- [Class Hierarchy](#class-hierarchy)
- [Classes](#classes)
- [Enums](#enums)
- [Global Functions and Constants](#global-functions-and-constants)

## Overview

The media header module reads what a media file's header says: the
container, the codecs, the duration, the sound's rate and channels and the
picture's size. A recorder reads its own result back with it, since a
platform records what its device has and not always what was asked for. It
reads WAV, MP4 and M4A (the movie box before or after the data), FLAC and
Ogg Opus; a WebM file is named without its details. The bytes come through
`MediaByteReader`: in memory from the default entry point, from a file
through `package:tom_media_model/io.dart`.

## Class Hierarchy

```text
MediaByteReader (interface)
├── MemoryMediaByteReader
└── FileMediaByteReader (io.dart)

MediaHeaderFacts
```

## Classes

### MediaByteReader

Bytes read at an offset.

| Property | Type | Description |
| --- | --- | --- |
| `length` | `int` | The number of bytes there are. |

| Method | Returns | Description |
| --- | --- | --- |
| `read` | `Future<Uint8List>` | Up to `count` bytes from `offset`; fewer at the end. |

### MemoryMediaByteReader

A `MediaByteReader` over bytes in memory. Implements `MediaByteReader`.

| Constructor | Description |
| --- | --- |
| `MemoryMediaByteReader` | Takes the bytes. |

| Property | Type | Description |
| --- | --- | --- |
| `bytes` | `Uint8List` | The bytes read. |
| `length` | `int` | Their number. |

| Method | Returns | Description |
| --- | --- | --- |
| `read` | `Future<Uint8List>` | A view of the bytes asked for. |

### FileMediaByteReader

`package:tom_media_model/io.dart`. A `MediaByteReader` over a file; each
read opens the file, reads at the offset and closes it. Implements
`MediaByteReader`.

| Constructor | Description |
| --- | --- |
| `FileMediaByteReader` | Takes a `File`; its length is read once. |
| `FileMediaByteReader.open` | Static: a reader over the file at a path, or null when there is no such file. |

| Property | Type | Description |
| --- | --- | --- |
| `file` | `File` | The file read. |
| `length` | `int` | Its length. |

| Method | Returns | Description |
| --- | --- | --- |
| `read` | `Future<Uint8List>` | Up to `count` bytes from `offset`. |

### MediaHeaderFacts

What a header says; a field the header does not state is null.

| Constructor | Description |
| --- | --- |
| `MediaHeaderFacts` | `container` required; `duration`, `audioCodec`, `sampleRate`, `channels`, `videoCodec`, `width`, `height`. |

| Property | Type | Description |
| --- | --- | --- |
| `container` | `MediaContainer` | The container. |
| `duration` | `Duration?` | How long the media is. |
| `audioCodec` | `String?` | `pcm`, `float`, `aac`, `opus`, `flac`. |
| `sampleRate` | `int?` | Sample frames a second of the sound. |
| `channels` | `int?` | Channels of the sound. |
| `videoCodec` | `String?` | `avc1`, `hvc1`, ... |
| `width` | `int?` | The picture's width. |
| `height` | `int?` | The picture's height. |
| `hasVideo` | `bool` | Whether the header names a picture track. |
| `mimeType` | `String` | `audio/mp4` or `video/mp4`, `audio/webm` or `video/webm`, else the container's type. |

## Enums

### MediaContainer

| Value | Description |
| --- | --- |
| `wav` | RIFF WAVE. |
| `mp4` | MPEG-4 (MP4, M4A, MOV). |
| `flac` | FLAC. |
| `ogg` | Ogg, with Opus read. |
| `webm` | WebM or Matroska, named only. |

| Property | Type | Description |
| --- | --- | --- |
| `mimeType` | `String` | The container's media type. |

## Global Functions and Constants

| Function | Returns | Description |
| --- | --- | --- |
| `readMediaHeader(MediaByteReader reader)` | `Future<MediaHeaderFacts?>` | What the header says; null when the container is none of `MediaContainer` or the header is cut short. |
