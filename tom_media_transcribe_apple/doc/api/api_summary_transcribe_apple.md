# Tom Media Transcribe Apple API Reference: Transcribe Apple Module

## Table of Contents

- [Overview](#overview)
- [Class Hierarchy](#class-hierarchy)
- [Classes](#classes)

## Overview

Apple's Speech framework on macOS and iOS, on the device only, as a
`MediaTranscriber`.

## Class Hierarchy

```text
MediaTranscriber (interface, tom_media_transcribe)  ← AppleTranscriber
```

## Classes

### AppleTranscriber

| Member | Description |
| --- | --- |
| `AppleTranscriber({locale = 'en-US'})` | A transcriber for one locale. |
| `locale` | The locale recognized. |
| `description` | `Apple Speech (<locale>)`, 16 kHz mono, the locale as its one language, word times and confidence, `sendsAudio` false. |
| `capabilities({cancel})` | Available, or unavailable with the system's reason and a code (`permissionRefused`, `unsupported`, `unavailable`); asks for no permission. |
| `transcribe(sound, {language, onProgress, cancel})` | `Future<MediaTranscript>`: a segment per utterance with words, times and confidence. `MediaUnsupported` for another language or format, a typed `MediaException` with the system's message when the recognition fails, `TomOperationCancelled` when cancelled. One call at a time. |
| `dispose()` | Ends the transcriber after the call under way. |
