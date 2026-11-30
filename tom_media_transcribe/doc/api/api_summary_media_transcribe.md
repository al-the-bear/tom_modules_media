# Tom Media Transcribe API Reference: Media Transcribe Module

## Table of Contents

- [Overview](#overview)
- [Class Hierarchy](#class-hierarchy)
- [Classes](#classes)
- [Testing](#testing)

## Overview

The media transcribe module provides the transcript interface of the Tom
media packages: a transcriber and the description an engine gives of itself.
It holds no engine. `testing.dart` adds a fake.

## Class Hierarchy

```text
MediaTranscriber (interface)   ← FakeTranscriber
TranscriberDescription
```

## Classes

### MediaTranscriber

Turns sound into a transcript.

| Property | Type | Description |
| --- | --- | --- |
| `description` | `TranscriberDescription` | What this engine is. |

| Method | Returns | Description |
| --- | --- | --- |
| `capabilities` | `Future<MediaCapability>` | Whether the engine can be used here and now. |
| `transcribe` | `Future<MediaTranscript>` | The transcript of a stream of chunks in the engine's input format; `language`, `onProgress`, `cancel` optional. |
| `dispose` | `Future<void>` | Releases the engine and its model. |

### TranscriberDescription

What an engine is, read before it is used.

| Constructor | Description |
| --- | --- |
| `TranscriberDescription` | `engine` and `inputFormat` required; the flags default to false. |
| `TranscriberDescription.fromJson` | Reads the JSON form. |

| Property | Type | Description |
| --- | --- | --- |
| `engine` | `String` | The engine and model as they name themselves. |
| `inputFormat` | `PcmFormat` | The format the engine takes sound in. |
| `languages` | `List<String>?` | The languages understood; null when very many. |
| `detectsLanguage` | `bool` | Whether the engine finds the language itself. |
| `wordTimes` | `bool` | Whether transcripts carry word times. |
| `confidence` | `bool` | Whether transcripts carry a confidence. |
| `sendsAudio` | `bool` | Whether the sound leaves the device. |

| Method | Returns | Description |
| --- | --- | --- |
| `understands` | `bool` | Whether a language is understood, by its primary subtag. |
| `toJson` | `JsonMap` | The JSON form. |

## Testing

`package:tom_media_transcribe/testing.dart`.

### FakeTranscriber

A transcriber that recognises nothing. Implements `MediaTranscriber`.

| Constructor | Description |
| --- | --- |
| `FakeTranscriber` | `description`, `capability`, `transcript`, `answer`; by default available and answering "Hello." |

| Property | Type | Description |
| --- | --- | --- |
| `description` | `TranscriberDescription` | The description. |
| `capability` | `MediaCapability` | What `capabilities` answers. |
| `transcript` | `MediaTranscript` | What `transcribe` answers when `answer` is null. |
| `answer` | `MediaTranscript Function(Duration, String?)?` | Makes the transcript from the length heard and the language. |
| `languages` | `List<String?>` | The language of every call. |
| `heard` | `List<Duration>` | The length of the sound of every call. |
| `disposed` | `bool` | Whether `dispose` was called. |

| Method | Returns | Description |
| --- | --- | --- |
| `capabilities` | `Future<MediaCapability>` | As the interface. |
| `transcribe` | `Future<MediaTranscript>` | As the interface. |
| `dispose` | `Future<void>` | As the interface. |
