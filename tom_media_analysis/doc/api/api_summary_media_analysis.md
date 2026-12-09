# Tom Media Analysis API Reference: Media Analysis Module

## Table of Contents

- [Overview](#overview)
- [Class Hierarchy](#class-hierarchy)
- [Classes](#classes)
- [Extensions](#extensions)
- [Testing](#testing)

## Overview

The media analysis module provides the analysis interfaces of the Tom media
packages: signal figures, tempo and key, speech stretches, speakers and
sound events. It
holds no implementation. `testing.dart` adds fakes.

## Class Hierarchy

```text
MediaAnalyzer (interface)
├── MediaSignalAnalyzer (interface)       ← FakeSignalAnalyzer
├── MediaMusicAnalyzer (interface)        ← FakeMusicAnalyzer
├── MediaSpeechDetector (interface)       ← FakeSpeechDetector
├── MediaSpeakerAnalyzer (interface)      ← FakeSpeakerAnalyzer
└── MediaSoundEventAnalyzer (interface)   ← FakeSoundEventAnalyzer
```

## Classes

### MediaAnalyzer

What every analyzer answers.

| Method | Returns | Description |
| --- | --- | --- |
| `capabilities` | `Future<MediaCapability>` | Whether this analysis can be done here and now. |
| `dispose` | `Future<void>` | Releases what the analyzer holds. |

### MediaSignalAnalyzer

Measures the signal of one sound, fed chunk by chunk. Implements
`MediaAnalyzer`.

| Method | Returns | Description |
| --- | --- | --- |
| `add` | `void` | Takes the next chunk; every chunk has the format of the first. |
| `finish` | `AudioAnalysis` | Ends the sound and gives its figures. |

### MediaMusicAnalyzer

Finds the tempo and key of one sound, fed chunk by chunk. Implements
`MediaAnalyzer`.

| Method | Returns | Description |
| --- | --- | --- |
| `add` | `void` | Takes the next chunk; every chunk has the format of the first. |
| `finish` | `MusicAnalysis` | Ends the sound and gives the tempo and key, each with its alternative, null where there is none. |

### MediaSpeechDetector

Finds where somebody speaks. Implements `MediaAnalyzer`.

| Property | Type | Description |
| --- | --- | --- |
| `inputFormat` | `PcmFormat` | The format it takes sound in. |

| Method | Returns | Description |
| --- | --- | --- |
| `detect` | `Future<List<TimeSpan>>` | The stretches of speech, in order. |

### MediaSpeakerAnalyzer

Tells speakers apart. Implements `MediaAnalyzer`.

| Property | Type | Description |
| --- | --- | --- |
| `inputFormat` | `PcmFormat` | The format it takes sound in. |

| Method | Returns | Description |
| --- | --- | --- |
| `separate` | `Future<List<SpeakerTurn>>` | The turns in order; `speakers` is their number when known. |

### MediaSoundEventAnalyzer

Names the kinds of sound heard. Implements `MediaAnalyzer`.

| Property | Type | Description |
| --- | --- | --- |
| `inputFormat` | `PcmFormat` | The format it takes sound in. |

| Method | Returns | Description |
| --- | --- | --- |
| `tag` | `Future<List<SoundEvent>>` | The `top` likeliest kinds of sound, the likeliest first. |

## Extensions

### MediaSignalAnalyzerStream

On `MediaSignalAnalyzer`.

| Method | Returns | Description |
| --- | --- | --- |
| `analyze` | `Future<AudioAnalysis>` | Adds every chunk of a stream and finishes, with `total`, `onProgress` and `cancel`. |

### MediaMusicAnalyzerStream

On `MediaMusicAnalyzer`.

| Method | Returns | Description |
| --- | --- | --- |
| `analyze` | `Future<MusicAnalysis>` | Adds every chunk of a stream and finishes, with `total`, `onProgress` and `cancel`. |

## Testing

`package:tom_media_analysis/testing.dart`.

### FakeSignalAnalyzer

Implements `MediaSignalAnalyzer`.

| Constructor | Description |
| --- | --- |
| `FakeSignalAnalyzer` | `capability` and `result`. |

| Property | Type | Description |
| --- | --- | --- |
| `capability` | `MediaCapability` | What `capabilities` answers. |
| `result` | `AudioAnalysis` | The figures `finish` gives, with the duration of what was added. |
| `added` | `List<AudioChunk>` | The chunks added. |
| `finished` | `bool` | Whether `finish` was called. |
| `disposed` | `bool` | Whether `dispose` was called. |

| Method | Returns | Description |
| --- | --- | --- |
| `add` | `void` | As the interface. |
| `finish` | `AudioAnalysis` | As the interface. |
| `capabilities` | `Future<MediaCapability>` | As the interface. |
| `dispose` | `Future<void>` | As the interface. |

### FakeMusicAnalyzer

Implements `MediaMusicAnalyzer`.

| Constructor | Description |
| --- | --- |
| `FakeMusicAnalyzer` | `capability` and `result` (by default 120 BPM or 60, C major or A minor). |

| Property | Type | Description |
| --- | --- | --- |
| `capability` | `MediaCapability` | What `capabilities` answers. |
| `result` | `MusicAnalysis` | What `finish` gives, with the duration of what was added. |
| `added` | `List<AudioChunk>` | The chunks added. |
| `finished` | `bool` | Whether `finish` was called. |
| `disposed` | `bool` | Whether `dispose` was called. |

| Method | Returns | Description |
| --- | --- | --- |
| `add` | `void` | As the interface. |
| `finish` | `MusicAnalysis` | As the interface. |
| `capabilities` | `Future<MediaCapability>` | As the interface. |
| `dispose` | `Future<void>` | As the interface. |

### FakeSpeechDetector

Implements `MediaSpeechDetector`.

| Constructor | Description |
| --- | --- |
| `FakeSpeechDetector` | `capability`, `stretches`, `inputFormat`. |

| Property | Type | Description |
| --- | --- | --- |
| `capability` | `MediaCapability` | What `capabilities` answers. |
| `stretches` | `List<TimeSpan>` | What `detect` answers. |
| `inputFormat` | `PcmFormat` | The format. |
| `heard` | `List<Duration>` | The length of the sound of every call. |
| `disposed` | `bool` | Whether `dispose` was called. |

| Method | Returns | Description |
| --- | --- | --- |
| `detect` | `Future<List<TimeSpan>>` | As the interface. |
| `capabilities` | `Future<MediaCapability>` | As the interface. |
| `dispose` | `Future<void>` | As the interface. |

### FakeSpeakerAnalyzer

Implements `MediaSpeakerAnalyzer`.

| Constructor | Description |
| --- | --- |
| `FakeSpeakerAnalyzer` | `capability`, `turns`, `inputFormat`. |

| Property | Type | Description |
| --- | --- | --- |
| `capability` | `MediaCapability` | What `capabilities` answers. |
| `turns` | `List<SpeakerTurn>` | What `separate` answers. |
| `inputFormat` | `PcmFormat` | The format. |
| `speakerCounts` | `List<int?>` | The number of speakers given to every call. |
| `disposed` | `bool` | Whether `dispose` was called. |

| Method | Returns | Description |
| --- | --- | --- |
| `separate` | `Future<List<SpeakerTurn>>` | As the interface. |
| `capabilities` | `Future<MediaCapability>` | As the interface. |
| `dispose` | `Future<void>` | As the interface. |

### FakeSoundEventAnalyzer

Implements `MediaSoundEventAnalyzer`.

| Constructor | Description |
| --- | --- |
| `FakeSoundEventAnalyzer` | `capability`, `events`, `inputFormat`. |

| Property | Type | Description |
| --- | --- | --- |
| `capability` | `MediaCapability` | What `capabilities` answers. |
| `events` | `List<SoundEvent>` | What `tag` answers the first `top` of. |
| `inputFormat` | `PcmFormat` | The format. |
| `disposed` | `bool` | Whether `dispose` was called. |

| Method | Returns | Description |
| --- | --- | --- |
| `tag` | `Future<List<SoundEvent>>` | As the interface. |
| `capabilities` | `Future<MediaCapability>` | As the interface. |
| `dispose` | `Future<void>` | As the interface. |
