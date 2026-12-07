# Tom Media Sherpa API Reference: Sherpa Module

## Table of Contents

- [Overview](#overview)
- [Class Hierarchy](#class-hierarchy)
- [The engine](#the-engine)
- [Speech stretches](#speech-stretches)
- [Models and constants](#models-and-constants)
- [Testing](#testing)

## Overview

sherpa-onnx for the media packages: the engine started once and run off
the UI thread, recognizers and Silero VAD opened from model paths, speech
stretches with level evening and margins.

## Class Hierarchy

```text
SherpaEngine (abstract)      ← SherpaChannelEngine (isolate, Web Worker), FakeSherpaEngine
SherpaRecognizer (interface)
SherpaDetector (interface)
SherpaDiarizer (interface)
SherpaTagger (interface)
SherpaDiarizerSettings
SherpaRecognizerModel
SherpaDetectorSettings
SherpaRecognition
SpeechStretcher, SpeechStretch
LevelEvener
SherpaBackendError (Exception)
```

## The engine

### SherpaEngine

| Member | Description |
| --- | --- |
| `static start({threads = 2})` | `Future<SherpaEngine>`: the engine of this platform, started once; `MediaUnavailable` where none is registered or it cannot load. |
| `static starter` | `SherpaStarter?`: set by the plugin's registration. |
| `static forget(engine)` | Lets `start` begin a new engine once this one is disposed. |
| `runsIn` | `isolate`, `web worker` or `fake`. |
| `threads` | The threads a model computes with. |
| `openRecognizer(model)` | `Future<SherpaRecognizer>`; `MediaFailed` when the files do not make a model. |
| `openDetector(model, {settings})` | `Future<SherpaDetector>` over Silero VAD's file. |
| `openDiarizer({segmentation, embedding, settings})` | `Future<SherpaDiarizer>`: who speaks when, over pyannote segmentation and a speaker embedding model. |
| `tagsSoundEvents` | Whether `openTagger` works here: false in the browser. |
| `openTagger({model, labels})` | `Future<SherpaTagger>`: sound events, over CED and its class list; `MediaUnavailable` (`sherpaNoTaggingInBrowser`) where `tagsSoundEvents` is false. |
| `dispose()` | Stops the engine and frees what is open on it. |

### SherpaChannelEngine

`SherpaEngine` over a backend that takes requests (`SherpaSend`: an op and
its arguments in, the result out); the isolate's and the worker's.
`call(op, args)` sends one request and turns a failure into `MediaFailed`.
`SherpaBackendError` (`message`) is a failure inside a backend.

### SherpaRecognizerModel

| Constructor | Description |
| --- | --- |
| `.whisper({name, encoder, decoder, tokens, language = ''})` | Whisper; an empty language is detected. |
| `.transducer({name, encoder, decoder, joiner, tokens})` | A NeMo transducer (Parakeet). |

Properties `name`, `kind` (`SherpaModelKind.whisper`, `.nemoTransducer`),
`encoder`, `decoder`, `joiner`, `tokens`, `language`; `withLanguage(code)`;
`toMessage()`.

### SherpaRecognizer

`model`; `recognize(samples)` → `Future<SherpaRecognition>` (16 kHz mono);
`setLanguage(code)` (Whisper; a transducer ignores it); `close()`.

### SherpaRecognition

`text`, `tokens`, `times` (each token's start in seconds, as many as the
tokens where the model gives them), `language` (Whisper's, else empty).

### SherpaDetector and SherpaDetectorSettings

`accept(samples)` → the stretches that ended, as `SherpaSpeech` records
`({int start, int length})` in samples from the first sample given;
`flush()` → the stretches still open; `close()`. Settings: `threshold`
(0.5), `minSilence` (0.4 s), `minSpeech` (0.25 s), `maxSpeech` (25 s).

### SherpaDiarizer and SherpaDiarizerSettings

`diarize(samples)` → `Future<List<SherpaTurn>>` for the whole sound, the
record `({double start, double end, int speaker})` in seconds, in time
order; `close()`. Settings: `speakers` (null: found by `threshold`),
`threshold` (0.5), `minSpeech` (0.3 s), `minSilence` (0.5 s);
`toMessage()`.

### SherpaTagger

`tag(samples, {top = 5})` → `Future<List<SherpaEvent>>` for at most ten
seconds of 16 kHz mono, the record `({String name, double probability})`,
the most likely first; `close()`. `sherpaNoTaggingInBrowser` is the
`MediaUnavailable` an engine without tagging throws.

## Speech stretches

### SpeechStretcher

| Member | Description |
| --- | --- |
| `SpeechStretcher(detector, {margin = 250 ms, evenLevel = true, maxSpeech = 25 s})` | Stretches over a detector. |
| `stretches(sound, {onProgress, cancel})` | `Stream<SpeechStretch>`: 16 kHz mono chunks in, stretches out as they end; `MediaUnsupported` for another format, `TomOperationCancelled` when cancelled. |

`SpeechStretch`: `start`, `end`, `samples` (the original sound, margins
included).

### LevelEvener

`LevelEvener({target = -20, floor = -60, maxGain = 30, maxCut = 0,
speechAboveNoise = 6, band = 12, sampleRate = 16000})`;
`process(samples)` → the samples evened, as a new list. Speech more than
`band` dB below `target` is raised to the band's edge (by at most
`maxGain`); louder speech is lowered only by `maxCut`, none by default;
only sound above `floor` and `speechAboveNoise` above the noise between
words moves the level.

## Models and constants

| Name | Type | Description |
| --- | --- | --- |
| `sileroVad` | `MediaModel` | Silero VAD (MIT) from sherpa-onnx's release, for the model store. |
| `sherpaReleaseUrl` | `Uri` | The `asr-models` release the catalogues name. |
| `sherpaFormat` | `PcmFormat` | 16 kHz mono, what every model takes. |
| `openSpeechStretcher(engine, vad, {settings, margin, evenLevel})` | `Future<SpeechStretcher>` | A stretcher over Silero VAD fetched by the store. |

## Testing

`FakeSherpaEngine({recognize, speechAbove = 0.05, minSilence = 12,
failOpen, tagsSoundEvents = true, tag})` in `testing.dart`, `recognize` a
`FakeRecognition` (the model and the samples in, a `SherpaRecognition`
out), `tag` a `FakeTagging` (a window in, its events out; by default
`Speech` as likely as the window's peak): a detector that calls a window of
512 samples speech when its peak is above `speechAbove`, recognizers that
answer `recognize`, taggers that answer `tag` (none with
`tagsSoundEvents: false`, as in the browser); `recognized`, `languages` and
`tagged` list what they were given, `disposed` says whether it was
disposed.
