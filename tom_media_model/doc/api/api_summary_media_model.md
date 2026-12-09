# Tom Media Model API Reference: Media Model Module

## Table of Contents

- [Overview](#overview)
- [Class Hierarchy](#class-hierarchy)
- [Classes](#classes)
- [Enums](#enums)
- [Global Functions and Constants](#global-functions-and-constants)

## Overview

The media model module provides the values the Tom media packages exchange:
media sources, sound as sample chunks, frames, media facts, recordings,
transcripts, analysis results, capabilities, progress and typed errors. Every
value has `toJson()` and a `fromJson` constructor. Three measures say how
far a result agrees with what is known to be right: a transcript's word error
rate, speech stretches and speaker turns. The entry point also
exports `TomCancellationSource`, `TomCancellationToken` and
`TomOperationCancelled` from `tom_basics`.

## Class Hierarchy

```text
MediaSource (sealed)
├── MediaFileSource
├── MediaBytesSource
└── MediaUrlSource

MediaException (sealed, implements Exception)
├── MediaPermissionRefused
├── MediaNoDevice
├── MediaUnsupported
├── MediaUnavailable
└── MediaFailed

MediaJsonException (implements FormatException)

MediaCapability        PcmFormat            AudioChunk
MediaProgress          MediaFrame           MediaInfo
MediaDevice            AudioRecordingSettings
VideoRecordingSettings MediaRecording       AudioLevel
TranscriptWord         TranscriptSegment    MediaTranscript
TimeSpan               SpeakerTurn          SoundEvent
Loudness               Waveform             Spectrogram
AudioAnalysis          SpanAgreement        DiarizationError
MusicAnalysis          MusicTempo           MusicKeyEstimate
MusicKey               MusicMode (enum)
```

## Classes

### MediaSource

A piece of media an operation reads. Sealed.

| Constructor | Description |
| --- | --- |
| `MediaSource.file` | A file by its path (`MediaFileSource`). |
| `MediaSource.bytes` | Bytes in memory, with an optional `name` and `mimeType` (`MediaBytesSource`). |
| `MediaSource.url` | A URL, with an optional `mimeType` (`MediaUrlSource`). |
| `MediaSource.fromJson` | Reads the JSON form; the key `kind` is `file`, `bytes` or `url`. |

| Property | Type | Description |
| --- | --- | --- |
| `label` | `String` | A name to show. |

| Method | Returns | Description |
| --- | --- | --- |
| `toJson` | `JsonMap` | The JSON form. |

### MediaFileSource

A file by its path. Extends `MediaSource`.

| Property | Type | Description |
| --- | --- | --- |
| `path` | `String` | The path. |

### MediaBytesSource

Bytes in memory. Extends `MediaSource`.

| Property | Type | Description |
| --- | --- | --- |
| `bytes` | `Uint8List` | The data. |
| `name` | `String?` | A file name, where the bytes came with one. |
| `mimeType` | `String?` | The media type, where known. |

### MediaUrlSource

A URL. Extends `MediaSource`.

| Property | Type | Description |
| --- | --- | --- |
| `uri` | `Uri` | The URL: `https:`, or `blob:` in a browser. |
| `mimeType` | `String?` | The media type, where known. |

### PcmFormat

The format of uncompressed sound.

| Constructor | Description |
| --- | --- |
| `PcmFormat` | `sampleRate` (required) and `channels` (default 1). |
| `PcmFormat.fromJson` | Reads the JSON form. |

| Property | Type | Description |
| --- | --- | --- |
| `sampleRate` | `int` | Sample frames a second. |
| `channels` | `int` | Channels in a frame. |
| `speech` | `PcmFormat` | Static: 16 kHz mono. |

| Method | Returns | Description |
| --- | --- | --- |
| `durationOf` | `Duration` | The time a number of frames takes. |
| `framesIn` | `int` | The frames in a time, rounded down. |
| `toJson` | `JsonMap` | The JSON form. |

### AudioChunk

A piece of a stream of sound: interleaved float samples with their format
and start time.

| Constructor | Description |
| --- | --- |
| `AudioChunk` | `format`, `samples` and `start` (default zero). |
| `AudioChunk.fromInt16Bytes` | From signed 16-bit little-endian samples. |
| `AudioChunk.fromJson` | Reads the JSON form. |

| Property | Type | Description |
| --- | --- | --- |
| `format` | `PcmFormat` | The format. |
| `samples` | `Float32List` | Interleaved samples between -1 and 1. |
| `start` | `Duration` | Where the chunk starts in its source. |
| `frames` | `int` | Sample frames in the chunk. |
| `duration` | `Duration` | The time the chunk covers. |
| `end` | `Duration` | Where the chunk ends and the next starts. |

| Method | Returns | Description |
| --- | --- | --- |
| `channel` | `Float32List` | The samples of one channel. |
| `toMono` | `AudioChunk` | The channels averaged into one. |
| `toInt16Bytes` | `Uint8List` | Signed 16-bit little-endian bytes, clipped. |
| `toJson` | `JsonMap` | The JSON form. |

### MediaFrame

One picture of a video.

| Constructor | Description |
| --- | --- |
| `MediaFrame` | `time`, `width`, `height`, `bytes`, `format` (default JPEG), `exact` (default true). |
| `MediaFrame.fromJson` | Reads the JSON form. |

| Property | Type | Description |
| --- | --- | --- |
| `time` | `Duration` | The time of this frame in the video. |
| `width` | `int` | Width in pixels. |
| `height` | `int` | Height in pixels. |
| `bytes` | `Uint8List` | The encoded picture. |
| `format` | `MediaImageFormat` | How the bytes are encoded. |
| `exact` | `bool` | Whether this is the frame at the time asked for, not a key frame. |

| Method | Returns | Description |
| --- | --- | --- |
| `toJson` | `JsonMap` | The JSON form. |

### MediaInfo

What a platform says about a media file.

| Constructor | Description |
| --- | --- |
| `MediaInfo` | `hasAudio` and `hasVideo` required, every other field optional. |
| `MediaInfo.fromJson` | Reads the JSON form. |

| Property | Type | Description |
| --- | --- | --- |
| `hasAudio` | `bool` | Whether there is a sound track. |
| `hasVideo` | `bool` | Whether there is a picture. |
| `duration` | `Duration?` | The length the container states. |
| `container` | `String?` | The container by its usual name. |
| `sizeBytes` | `int?` | The size. |
| `audioCodec` | `String?` | The audio codec. |
| `sampleRate` | `int?` | Sample frames a second. |
| `channels` | `int?` | Channels of the sound. |
| `videoCodec` | `String?` | The video codec. |
| `width` | `int?` | Width of the picture as shown. |
| `height` | `int?` | Height of the picture as shown. |
| `frameRate` | `double?` | Frames a second. |

| Method | Returns | Description |
| --- | --- | --- |
| `toJson` | `JsonMap` | The JSON form. |

### MediaDevice

A microphone or a camera.

| Constructor | Description |
| --- | --- |
| `MediaDevice` | `id`, `label`, `kind`. |
| `MediaDevice.fromJson` | Reads the JSON form. |

| Property | Type | Description |
| --- | --- | --- |
| `id` | `String` | The platform's identifier. |
| `label` | `String` | The name to show. |
| `kind` | `MediaDeviceKind` | Microphone or camera. |

| Method | Returns | Description |
| --- | --- | --- |
| `toJson` | `JsonMap` | The JSON form. |

### AudioRecordingSettings

What an audio recording is asked to be.

| Constructor | Description |
| --- | --- |
| `AudioRecordingSettings` | Defaults: AAC-LC, 44.1 kHz, one channel, the default device. |
| `AudioRecordingSettings.fromJson` | Reads the JSON form. |

| Property | Type | Description |
| --- | --- | --- |
| `format` | `AudioFileFormat` | The file format. |
| `sampleRate` | `int` | Sample frames a second. |
| `channels` | `int` | Channels. |
| `bitRate` | `int?` | Bits a second of a compressed format. |
| `device` | `MediaDevice?` | The microphone; null is the default. |

| Method | Returns | Description |
| --- | --- | --- |
| `toJson` | `JsonMap` | The JSON form. |

### VideoRecordingSettings

What a video recording is asked to be.

| Constructor | Description |
| --- | --- |
| `VideoRecordingSettings` | Defaults: 1280×720, with sound, the first camera. |
| `VideoRecordingSettings.fromJson` | Reads the JSON form. |

| Property | Type | Description |
| --- | --- | --- |
| `width` | `int` | The picture's width asked for. |
| `height` | `int` | The picture's height asked for. |
| `frameRate` | `double?` | Frames a second. |
| `withAudio` | `bool` | Whether sound is recorded. |
| `camera` | `MediaDevice?` | The camera; null is the first. |
| `microphone` | `MediaDevice?` | The microphone; null is the default. |

| Method | Returns | Description |
| --- | --- | --- |
| `toJson` | `JsonMap` | The JSON form. |

### MediaRecording

A recording that was made, as recorded.

| Constructor | Description |
| --- | --- |
| `MediaRecording` | `source`, `duration`, `mimeType` required. |
| `MediaRecording.fromJson` | Reads the JSON form. |

| Property | Type | Description |
| --- | --- | --- |
| `source` | `MediaSource` | Where the recording is. |
| `duration` | `Duration` | How long was recorded. |
| `mimeType` | `String` | The media type as recorded. |
| `sizeBytes` | `int?` | The size. |
| `sampleRate` | `int?` | Sample frames a second, as recorded. |
| `channels` | `int?` | Channels, as recorded. |
| `width` | `int?` | Width of the picture; null for sound alone. |
| `height` | `int?` | Height of the picture; null for sound alone. |
| `isVideo` | `bool` | Whether the recording has a picture. |

| Method | Returns | Description |
| --- | --- | --- |
| `toJson` | `JsonMap` | The JSON form. |

### AudioLevel

The level of the sound being recorded.

| Constructor | Description |
| --- | --- |
| `AudioLevel` | `dbfs` and `at`. |
| `AudioLevel.fromJson` | Reads the JSON form. |

| Property | Type | Description |
| --- | --- | --- |
| `dbfs` | `double` | Decibels below full scale. |
| `at` | `Duration` | The recording time of the measurement. |
| `floorDbfs` | `double` | Static: the level reported for silence, -160. |

| Method | Returns | Description |
| --- | --- | --- |
| `meter` | `double` | The level on a meter of `range` decibels (default 60), 0 to 1. |
| `toJson` | `JsonMap` | The JSON form. |

### TranscriptWord

One word with its time.

| Constructor | Description |
| --- | --- |
| `TranscriptWord` | `text` and `start` required; `end`, `confidence` optional. |
| `TranscriptWord.fromJson` | Reads the JSON form. |

| Property | Type | Description |
| --- | --- | --- |
| `text` | `String` | The word. |
| `start` | `Duration` | Where it starts. |
| `end` | `Duration?` | Where it ends, where the engine says. |
| `confidence` | `double?` | 0 to 1, where the engine gives one. |

| Method | Returns | Description |
| --- | --- | --- |
| `toJson` | `JsonMap` | The JSON form. |

### TranscriptSegment

What is said between two times.

| Constructor | Description |
| --- | --- |
| `TranscriptSegment` | `start`, `end`, `text` required; `confidence`, `words`, `speaker` optional. |
| `TranscriptSegment.fromJson` | Reads the JSON form. |

| Property | Type | Description |
| --- | --- | --- |
| `start` | `Duration` | Where the segment starts. |
| `end` | `Duration` | Where it ends. |
| `text` | `String` | What is said. |
| `confidence` | `double?` | 0 to 1, where the engine gives one. |
| `words` | `List<TranscriptWord>` | The words with their times; may be empty. |
| `speaker` | `String?` | Who speaks, as a label of a speaker analysis. |
| `span` | `TimeSpan` | The stretch from `start` to `end`. |

| Method | Returns | Description |
| --- | --- | --- |
| `withSpeaker` | `TranscriptSegment` | This segment said by another speaker. |
| `toJson` | `JsonMap` | The JSON form. |

### MediaTranscript

A transcript: segments, language, engine.

| Constructor | Description |
| --- | --- |
| `MediaTranscript` | `segments` required; `language`, `engine` optional. |
| `MediaTranscript.fromJson` | Reads the JSON form. |

| Property | Type | Description |
| --- | --- | --- |
| `segments` | `List<TranscriptSegment>` | The segments in order. |
| `language` | `String?` | A BCP 47 tag, set or detected. |
| `engine` | `String?` | The engine and model that made it. |
| `duration` | `Duration` | Where the last segment ends. |
| `hasSpeakers` | `bool` | Whether any segment names its speaker. |

| Method | Returns | Description |
| --- | --- | --- |
| `withSpeakers` | `MediaTranscript` | Each segment given the speaker it overlaps longest. |
| `toText` | `String` | Plain text, a segment a line. |
| `toSrt` | `String` | SubRip subtitles. |
| `toWebVtt` | `String` | WebVTT subtitles. |
| `toJson` | `JsonMap` | The JSON form. |

### TimeSpan

A stretch of time.

| Constructor | Description |
| --- | --- |
| `TimeSpan` | `start` and `end`. |
| `TimeSpan.fromJson` | Reads the JSON form. |

| Property | Type | Description |
| --- | --- | --- |
| `start` | `Duration` | The start. |
| `end` | `Duration` | The end. |
| `duration` | `Duration` | The length. |

| Method | Returns | Description |
| --- | --- | --- |
| `overlap` | `Duration` | The time shared with another stretch. |
| `toJson` | `JsonMap` | The JSON form. |

### SpeakerTurn

A stretch in which one speaker talks.

| Constructor | Description |
| --- | --- |
| `SpeakerTurn` | `span` and `speaker`. |
| `SpeakerTurn.fromJson` | Reads the JSON form. |

| Property | Type | Description |
| --- | --- | --- |
| `span` | `TimeSpan` | The stretch. |
| `speaker` | `String` | A label of the analysis. |

| Method | Returns | Description |
| --- | --- | --- |
| `toJson` | `JsonMap` | The JSON form. |

### SpanAgreement

How far stretches found agree with stretches marked, over 10 ms frames
(`spanAgreement`).

| Property | Type | Description |
| --- | --- | --- |
| `precision` | `double` | The share of the time found that is marked. |
| `recall` | `double` | The share of the time marked that is found. |
| `f1` | `double` | Their harmonic mean. |

### DiarizationError

How far speaker turns found agree with marked ones (`diarizationError`).

| Property | Type | Description |
| --- | --- | --- |
| `rate` | `double` | Missed speech, false alarm and wrong speaker over the marked speech. |
| `speakersFound` | `int` | How many speakers the turns name. |
| `mapping` | `Map<String, String>` | Each speaker found to the marked speaker it overlaps most. |

### SoundEvent

A kind of sound heard.

| Constructor | Description |
| --- | --- |
| `SoundEvent` | `name` and `probability`. |
| `SoundEvent.fromJson` | Reads the JSON form. |

| Property | Type | Description |
| --- | --- | --- |
| `name` | `String` | The class as the model names it. |
| `probability` | `double` | 0 to 1. |

| Method | Returns | Description |
| --- | --- | --- |
| `toJson` | `JsonMap` | The JSON form. |

### Loudness

Loudness after EBU R128.

| Constructor | Description |
| --- | --- |
| `Loudness` | Every figure optional. |
| `Loudness.fromJson` | Reads the JSON form. |

| Property | Type | Description |
| --- | --- | --- |
| `integrated` | `double?` | Programme loudness in LUFS. |
| `shortTermMax` | `double?` | The largest short-term loudness in LUFS. |
| `range` | `double?` | Loudness range in LU. |

| Method | Returns | Description |
| --- | --- | --- |
| `toJson` | `JsonMap` | The JSON form. |

### Waveform

The shape of a sound for display.

| Constructor | Description |
| --- | --- |
| `Waveform` | `min`, `max` and `duration`. |
| `Waveform.fromJson` | Reads the JSON form. |

| Property | Type | Description |
| --- | --- | --- |
| `min` | `Float32List` | The lowest sample of each bucket. |
| `max` | `Float32List` | The highest sample of each bucket. |
| `duration` | `Duration` | The time the buckets cover. |
| `length` | `int` | The number of buckets. |

| Method | Returns | Description |
| --- | --- | --- |
| `toJson` | `JsonMap` | The JSON form. |

### Spectrogram

The frequencies of a sound over time for display.

| Constructor | Description |
| --- | --- |
| `Spectrogram` | `columns`, `bands`, `minHz`, `maxHz`, `duration`. |
| `Spectrogram.fromJson` | Reads the JSON form. |

| Property | Type | Description |
| --- | --- | --- |
| `columns` | `List<Float32List>` | One column per stretch of time, levels in dB. |
| `bands` | `int` | Frequency bands a column. |
| `minHz` | `double` | The lowest frequency. |
| `maxHz` | `double` | The highest frequency. |
| `duration` | `Duration` | The time the columns cover. |

| Method | Returns | Description |
| --- | --- | --- |
| `toJson` | `JsonMap` | The JSON form. |

### AudioAnalysis

The figures of a sound's signal.

| Constructor | Description |
| --- | --- |
| `AudioAnalysis` | `duration`, `peakDbfs`, `rmsDbfs`, `loudness` required. |
| `AudioAnalysis.fromJson` | Reads the JSON form. |

| Property | Type | Description |
| --- | --- | --- |
| `duration` | `Duration` | The length analysed. |
| `peakDbfs` | `double` | The largest sample in dBFS. |
| `rmsDbfs` | `double` | The root mean square in dBFS. |
| `truePeakDbtp` | `double?` | The true peak in dBTP, where measured. |
| `loudness` | `Loudness` | EBU R128 loudness. |
| `waveform` | `Waveform?` | The shape for display. |
| `spectrogram` | `Spectrogram?` | The frequencies over time for display. |

| Method | Returns | Description |
| --- | --- | --- |
| `toJson` | `JsonMap` | The JSON form. |

### MusicMode

Whether a key is major or minor: `major`, `minor`.

| Method | Returns | Description |
| --- | --- | --- |
| `parse` | `MusicMode` | `static`: reads `major` or `minor`; anything else is a `MediaJsonException`. |

### MusicKey

A key: a tonic and a mode.

| Constructor | Description |
| --- | --- |
| `MusicKey` | `tonic` (a pitch class, 0 = C to 11 = B) and `mode`. |
| `MusicKey.parse` | Reads a name as `name` writes it (`C`, `A#m`); a flat (`Bb`, `Ebm`) is read as the sharp of the same pitch. |
| `MusicKey.fromJson` | Reads the JSON form. |

| Property | Type | Description |
| --- | --- | --- |
| `pitchNames` | `List<String>` | `static const`: `C`, `C#` … `B`. |
| `tonic` | `int` | The pitch class of the tonic. |
| `mode` | `MusicMode` | Major or minor. |
| `tonicName` | `String` | The tonic's name, sharps for the black keys. |
| `name` | `String` | `C`, `A#m`: the tonic, `m` for minor. |
| `relative` | `MusicKey` | The key with the same notes and the other mode. |

| Method | Returns | Description |
| --- | --- | --- |
| `toJson` | `JsonMap` | `{tonic: "A#", mode: "minor"}`. |

### MusicTempo

The tempo of a sound, with the half or double of it that may be meant.

| Constructor | Description |
| --- | --- |
| `MusicTempo` | `bpm`, `alternative`, `confidence` required. |
| `MusicTempo.fromJson` | Reads the JSON form. |

| Property | Type | Description |
| --- | --- | --- |
| `bpm` | `double` | Beats per minute, the likelier reading. |
| `alternative` | `double` | The other reading, usually the half or double (JSON `alternativeBpm`). |
| `confidence` | `double` | 0 to 1, how clearly the beat repeats. |

| Method | Returns | Description |
| --- | --- | --- |
| `toJson` | `JsonMap` | The JSON form. |

### MusicKeyEstimate

A key, the second choice, and how sure the first is.

| Constructor | Description |
| --- | --- |
| `MusicKeyEstimate` | `key` and `alternative` required, `confidence` optional. |
| `MusicKeyEstimate.fromJson` | Reads the JSON form. |

| Property | Type | Description |
| --- | --- | --- |
| `key` | `MusicKey` | The likelier key. |
| `alternative` | `MusicKey` | The second choice, usually a near key. |
| `confidence` | `double?` | How far `key` stands above every key unrelated to it (its fifths, relative and parallel key left out), 0 to 1; null where the analyzer gives none. Written to JSON only when set. |

| Method | Returns | Description |
| --- | --- | --- |
| `toJson` | `JsonMap` | The JSON form. |

### MusicAnalysis

The tempo and key of a sound.

| Constructor | Description |
| --- | --- |
| `MusicAnalysis` | `duration` required; `tempo` and `key` optional. |
| `MusicAnalysis.fromJson` | Reads the JSON form. |

| Property | Type | Description |
| --- | --- | --- |
| `duration` | `Duration` | The length analysed. |
| `tempo` | `MusicTempo?` | Null for sound without a beat. |
| `key` | `MusicKeyEstimate?` | Null for sound without a key. |

| Method | Returns | Description |
| --- | --- | --- |
| `toJson` | `JsonMap` | The JSON form. |

### MediaCapability

Whether a capability is there, and if not, why.

| Constructor | Description |
| --- | --- |
| `MediaCapability.available` | The capability is there. |
| `MediaCapability.unavailable` | Not there: a reason in words and a `code` (default `unavailable`). |
| `MediaCapability.fromJson` | Reads the JSON form. |

| Property | Type | Description |
| --- | --- | --- |
| `available` | `bool` | Whether it can be used. |
| `code` | `MediaErrorCode?` | The kind of obstacle. |
| `reason` | `String?` | The obstacle in words. |

| Method | Returns | Description |
| --- | --- | --- |
| `ensure` | `void` | Throws the typed error of the obstacle; nothing when available. |
| `toException` | `MediaException?` | The typed error, or null when available. |
| `toJson` | `JsonMap` | The JSON form. |

### MediaProgress

How far an operation is.

| Constructor | Description |
| --- | --- |
| `MediaProgress` | `done` required; `total`, `note` optional. |
| `MediaProgress.fromJson` | Reads the JSON form. |

| Property | Type | Description |
| --- | --- | --- |
| `done` | `Duration` | The media time done. |
| `total` | `Duration?` | The whole, where known. |
| `note` | `String?` | What is being done. |
| `fraction` | `double?` | `done` of `total`, 0 to 1; null when unknown. |

| Method | Returns | Description |
| --- | --- | --- |
| `toJson` | `JsonMap` | The JSON form. |

### MediaException

A media operation that did not happen. Sealed; implements `Exception`.

| Constructor | Description |
| --- | --- |
| `MediaException.fromJson` | Reads the JSON form into the subtype its `code` names. |

| Property | Type | Description |
| --- | --- | --- |
| `message` | `String` | What did not happen, in words for a user. |
| `detail` | `String?` | The platform's own reason. |
| `code` | `MediaErrorCode` | The kind of error. |

| Method | Returns | Description |
| --- | --- | --- |
| `toJson` | `JsonMap` | The JSON form. |

### MediaPermissionRefused

Permission was refused or withdrawn. Extends `MediaException`.

### MediaNoDevice

No such device. Extends `MediaException`.

### MediaUnsupported

The platform cannot read this file or has no codec for it. Extends
`MediaException`.

### MediaUnavailable

The capability is not available here. Extends `MediaException`.

### MediaFailed

The operation started and failed. Extends `MediaException`.

### MediaJsonException

The JSON form of a value was not what its type reads. Implements
`FormatException`.

| Property | Type | Description |
| --- | --- | --- |
| `message` | `String` | What is wrong, naming the key. |
| `source` | `Object?` | The JSON that was read. |
| `offset` | `int?` | Always null. |

## Enums

### MediaErrorCode

| Value | Description |
| --- | --- |
| `permissionRefused` | Permission refused. |
| `noDevice` | No such device. |
| `unsupported` | File or codec not readable here. |
| `unavailable` | Capability not on this platform or not installed. |
| `failed` | Started and failed. |

### AudioFileFormat

Each value has `extension` and `mimeType`.

| Value | Description |
| --- | --- |
| `aacLc` | AAC-LC in an MPEG-4 file (`m4a`). |
| `opus` | Opus. |
| `flac` | FLAC. |
| `wav` | 16-bit PCM in a WAV file. |

| Property | Type | Description |
| --- | --- | --- |
| `extension` | `String` | The usual file extension. |
| `mimeType` | `String` | The usual media type. |

### MediaImageFormat

Each value has `mimeType`.

| Value | Description |
| --- | --- |
| `jpeg` | JPEG. |
| `png` | PNG. |
| `rgba` | Uncompressed, four bytes a pixel. |

| Property | Type | Description |
| --- | --- | --- |
| `mimeType` | `String` | The media type. |

### MediaDeviceKind

| Value | Description |
| --- | --- |
| `microphone` | A microphone. |
| `camera` | A camera. |

## Global Functions and Constants

| Function | Returns | Description |
| --- | --- | --- |
| `comparableWords(text)` | `List<String>` | The words as compared: lower case, letters, digits, apostrophes inside a word. |
| `wordErrorRate(reference, hypothesis)` | `double` | Substitutions, deletions and insertions over the reference's words; 0 for a reference without words. |
| `spanAgreement(found, marked, length)` | `SpanAgreement` | Stretches found against stretches marked, over 10 ms frames. |
| `diarizationError(found, marked, speech, length)` | `DiarizationError` | Speaker turns found against marked turns inside the marked speech, over 10 ms frames without a collar; speakers mapped by largest overlap. |

| Typedef | Description |
| --- | --- |
| `JsonMap` | `Map<String, Object?>`, a JSON object. |
| `MediaProgressCallback` | `void Function(MediaProgress progress)`. |
