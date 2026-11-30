# Tom Media Extract API Reference: Media Extract Module

## Table of Contents

- [Overview](#overview)
- [Class Hierarchy](#class-hierarchy)
- [Classes](#classes)
- [Global Functions and Constants](#global-functions-and-constants)
- [Testing](#testing)

## Overview

The media extract module provides the extraction interface of the Tom media
packages: a media file's facts, its sound as sample chunks or a WAV file,
and still frames. It holds no implementation. `testing.dart` adds a fake.

## Class Hierarchy

```text
MediaCapability (tom_media_model)
└── ExtractorCapabilities

MediaExtractor (interface)   ← FakeMediaExtractor
```

## Classes

### MediaExtractor

Reads media files: their facts, their sound, their frames.

| Method | Returns | Description |
| --- | --- | --- |
| `capabilities` | `Future<ExtractorCapabilities>` | What can be extracted here. |
| `info` | `Future<MediaInfo>` | What the platform says about a source. |
| `audio` | `Stream<AudioChunk>` | The sound in the `PcmFormat` asked for, from `start` for `duration`, exact to the sample. |
| `audioToWav` | `Future<MediaSource>` | The sound as a 16-bit WAV file at `path`, or as bytes. |
| `frame` | `Future<MediaFrame>` | The frame at `at`, exact or the nearest key frame, scaled to `maxWidth`. |
| `frames` | `Stream<MediaFrame>` | The frames at `times`, with the file kept open. |
| `thumbnails` | `Future<List<MediaFrame>>` | `count` key-frame pictures spread evenly, `width` wide. |
| `dispose` | `Future<void>` | Releases the extractor. |

### ExtractorCapabilities

What an extractor offers here. Extends `MediaCapability`.

| Constructor | Description |
| --- | --- |
| `ExtractorCapabilities.available` | `audio`, `frames`, `streamsLongMedia` default true. |
| `ExtractorCapabilities.unavailable` | A reason in words and a code; nothing is offered. |

| Property | Type | Description |
| --- | --- | --- |
| `audio` | `bool` | Whether sound can be extracted. |
| `frames` | `bool` | Whether frames can be extracted. |
| `streamsLongMedia` | `bool` | Whether a long file is read in pieces. |
| `requirements` | `List<String>` | What has to be installed for files that do not open. |

| Method | Returns | Description |
| --- | --- | --- |
| `toJson` | `JsonMap` | The JSON form. |

## Global Functions and Constants

| Function | Returns | Description |
| --- | --- | --- |
| `thumbnailTimes` | `List<Duration>` | The middles of `count` equal parts of a duration. |
| `intervalTimes` | `List<Duration>` | The times from `start` every `interval` up to, not including, `end`. |

## Testing

`package:tom_media_extract/testing.dart`.

### FakeMediaExtractor

An extractor that decodes nothing. Implements `MediaExtractor`.

| Constructor | Description |
| --- | --- |
| `FakeMediaExtractor` | `capability`, `mediaInfo`, `chunk`, `sample`; by default a ten-second MP4 of 320×240. |

| Property | Type | Description |
| --- | --- | --- |
| `capability` | `ExtractorCapabilities` | What `capabilities` answers. |
| `mediaInfo` | `MediaInfo` | What `info` answers for every source. |
| `chunk` | `Duration` | The length of the chunks `audio` yields. |
| `sample` | `double Function(int, int)?` | The value of a sample by frame and channel; silence when null. |
| `unsupported` | `Map<MediaSource, String>` | Sources that fail, with the platform's reason. |
| `calls` | `List<String>` | The calls made, as `name(source label)`. |
| `disposed` | `bool` | Whether `dispose` was called. |

| Method | Returns | Description |
| --- | --- | --- |
| `capabilities` | `Future<ExtractorCapabilities>` | As the interface. |
| `info` | `Future<MediaInfo>` | As the interface. |
| `audio` | `Stream<AudioChunk>` | As the interface. |
| `audioToWav` | `Future<MediaSource>` | As the interface. |
| `frame` | `Future<MediaFrame>` | As the interface. |
| `frames` | `Stream<MediaFrame>` | As the interface. |
| `thumbnails` | `Future<List<MediaFrame>>` | As the interface. |
| `dispose` | `Future<void>` | As the interface. |
