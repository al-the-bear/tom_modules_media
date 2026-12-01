# Tom Media Transcribe Sherpa API Reference: Transcribe Sherpa Module

## Table of Contents

- [Overview](#overview)
- [Class Hierarchy](#class-hierarchy)
- [Classes](#classes)
- [Functions](#functions)

## Overview

Transcripts on the device with Whisper and Parakeet over sherpa-onnx:
`SherpaTranscriber` implements `MediaTranscriber`, and
`SherpaSpeechModels` is the catalogue of its models for the model store.

## Class Hierarchy

```text
MediaTranscriber (interface, tom_media_transcribe)  ← SherpaTranscriber
SherpaSpeechModels
```

## Classes

### SherpaTranscriber

| Member | Description |
| --- | --- |
| `SherpaTranscriber(model, {required vad, engine})` | A transcriber over a speech model of `SherpaSpeechModels` and Silero VAD, both `LocalModel`s of the store; loads nothing yet. `engine` defaults to `SherpaEngine.start()`. |
| `SherpaTranscriber.open(model, {required vad, engine})` | `Future<SherpaTranscriber>` with the model loaded; `MediaUnavailable` where the engine cannot run, `MediaFailed` where the model does not load. |
| `model`, `vad` | The `LocalModel`s. |
| `description` | `TranscriberDescription`: engine `sherpa-onnx <name>`, 16 kHz mono, languages (Parakeet's 25, or none for Whisper), `detectsLanguage` (Whisper), `wordTimes` (Parakeet), no confidence, `sendsAudio` false. |
| `capabilities({cancel})` | Loads the model; available, or unavailable with the reason. |
| `transcribe(sound, {language, onProgress, cancel})` | `Future<MediaTranscript>`: segments per stretch of speech, words with times from Parakeet, the language (Whisper's detected or the one given). `MediaUnsupported` for a language the model lacks or sound in another format; `TomOperationCancelled` when cancelled. One call at a time per transcriber. |
| `dispose()` | Frees the model; the engine stays for other users. |

### SherpaSpeechModels

| Member | Type | Description |
| --- | --- | --- |
| `parakeetV3` | `MediaModel` | NVIDIA Parakeet TDT 0.6b v3, int8 (CC-BY-4.0). |
| `whisperBase` | `MediaModel` | OpenAI Whisper base, int8 (MIT). |
| `whisperSmall` | `MediaModel` | OpenAI Whisper small, int8 (MIT). |
| `all` | `List<MediaModel>` | The three. |
| `parakeetLanguages` | `List<String>` | Parakeet's 25 languages, ISO 639-1. |
| `recognizerOf(local)` | `SherpaRecognizerModel?` | The engine's view of a fetched model; null for a model not in the catalogue. |

## Functions

| Function | Returns | Description |
| --- | --- | --- |
| `isNoiseLabel(text)` | `bool` | Whether a recognition is empty or a Whisper label such as `(static)` or `[BLANK_AUDIO]`. |
| `wordsOf(tokens, times, offset)` | `List<TranscriptWord>` | Words from tokens and their times: a token starting with a space or `▁` starts a word; empty without a time per token. |
