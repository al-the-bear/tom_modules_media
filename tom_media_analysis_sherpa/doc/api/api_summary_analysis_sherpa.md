# Tom Media Analysis Sherpa API Reference: Analysis Sherpa Module

## Table of Contents

- [Overview](#overview)
- [Class Hierarchy](#class-hierarchy)
- [Classes](#classes)
- [Functions](#functions)

## Overview

Audio analysis on the device over sherpa-onnx: speech stretches, who
speaks when, sound events, and `SherpaAnalysisModels`, the catalogue of
their models. Every analyzer takes 16 kHz sound (more channels averaged),
loads its models on the first call or through `open`, serves one call at a
time, and reports progress and takes a cancellation token.

## Class Hierarchy

```text
MediaAnalyzer (interface, tom_media_analysis)
└── SherpaAnalyzerBase<T> (abstract base)
    ├── SherpaSpeechDetector      implements MediaSpeechDetector
    ├── SherpaSpeakerAnalyzer     implements MediaSpeakerAnalyzer
    └── SherpaSoundEventAnalyzer  implements MediaSoundEventAnalyzer
SherpaAnalysisModels (catalogue)
```

## Classes

### SherpaAnalyzerBase

What the three share; not constructed directly.

| Member | Description |
| --- | --- |
| `inputFormat` | `PcmFormat`: 16 kHz mono. |
| `what` | `String`: the analyzer's name, for messages. |
| `engine` | The `SherpaEngine` it runs on, once loaded. |
| `load()` | Loads the models; `MediaUnavailable` where the engine cannot run, `MediaFailed` where a model does not load; tried again after a failure. |
| `capabilities({cancel})` | `MediaCapability`: available, or the reason (a disposed analyzer, a model that does not load, no tagging in the browser). |
| `openOn(engine)`, `closeOn(opened)` | What a subclass opens and frees. |
| `serially(body)` | Runs a call after the calls before it. |
| `dispose()` | Frees the models; a shared engine stays. |

### SherpaSpeechDetector

| Member | Description |
| --- | --- |
| `SherpaSpeechDetector(vad, {engine, settings = defaultSettings})` | A detector over Silero VAD (`sileroVad` fetched by the store). |
| `static open(vad, {engine, settings})` | The same, loaded. |
| `defaultSettings` | `SherpaDetectorSettings`: 0.3 s silence, 0.1 s speech at least, 30 s at most. |
| `vad`, `settings` | The model and the settings. |
| `detect(sound, {onProgress, cancel})` | `Future<List<TimeSpan>>`: the stretches, sorted; streamed. |

### SherpaSpeakerAnalyzer

| Member | Description |
| --- | --- |
| `SherpaSpeakerAnalyzer({segmentation, embedding, engine, threshold = 0.5})` | An analyzer over `speakerSegmentation` and `speakerEmbedding`. |
| `static open({segmentation, embedding, engine, threshold})` | The same, loaded. |
| `segmentation`, `embedding`, `threshold` | The models and the cluster threshold used when the number of speakers is not given. |
| `separate(sound, {speakers, onProgress, cancel})` | `Future<List<SpeakerTurn>>`: the whole sound collected, then separated; `speakers` (at least 1, else `ArgumentError`) forms exactly that many; speakers named `S1`, `S2`, … in order of first speech. |

### SherpaSoundEventAnalyzer

| Member | Description |
| --- | --- |
| `SherpaSoundEventAnalyzer(model, {engine})` | An analyzer over `cedMini`. |
| `static open(model, {engine})` | The same, loaded; `MediaUnavailable` in the browser. |
| `model` | The model. |
| `window` | `static const int` 160000: ten seconds of 16 kHz sound, CED's longest input. |
| `tag(sound, {top = 5, onProgress, cancel})` | `Future<List<SoundEvent>>`: per class the highest probability of any window, the `top` most likely first (`top` at least 1); `MediaUnavailable` in the browser. |

### SherpaAnalysisModels

| Member | Description |
| --- | --- |
| `speakerSegmentation` | `MediaModel`: pyannote segmentation 3.0 (int8), MIT; `model.int8.onnx` from a 7.0 MB archive. |
| `speakerEmbedding` | `MediaModel`: 3D-Speaker CAM++ (VoxCeleb), Apache-2.0; 29.6 MB. |
| `cedMini` | `MediaModel`: CED mini (int8), Apache-2.0; `model.int8.onnx` and `class_labels_indices.csv` from a 47.7 MB archive. |
| `all` | Every model, `sileroVad` first. |

## Functions

| Function | Returns | Description |
| --- | --- | --- |
| `speakerTurnsOf(turns)` | `List<SpeakerTurn>` | The engine's turns sorted by start, the speakers named `S1`, `S2`, … in order of first speech. |

The entry point also exports `SherpaEngine` and `sileroVad` from
`tom_media_sherpa`, and `MediaModel`, `MediaModelStore`, `LocalModel`,
`InstalledModel`, `ModelLicence`, `ModelProgress` and
`ModelProgressCallback` from `tom_media_model_store`.
