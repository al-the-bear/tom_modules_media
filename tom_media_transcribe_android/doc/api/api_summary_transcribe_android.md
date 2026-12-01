# Tom Media Transcribe Android API Reference: Transcribe Android Module

## Table of Contents

- [Overview](#overview)
- [Class Hierarchy](#class-hierarchy)
- [Classes](#classes)

## Overview

Android's `SpeechRecognizer` over a file (Android 13), on the device only,
as a `MediaTranscriber`.

## Class Hierarchy

```text
MediaTranscriber (interface, tom_media_transcribe)  ← AndroidTranscriber
```

## Classes

### AndroidTranscriber

| Member | Description |
| --- | --- |
| `AndroidTranscriber({locale = 'en-US'})` | A transcriber for one locale. |
| `locale` | The locale recognized. |
| `description` | `Android SpeechRecognizer (<locale>)`, 16 kHz mono, the locale as its one language, no word times, no confidence, `sendsAudio` false. |
| `capabilities({cancel})` | Available when the on-device pack for the locale is installed; otherwise unavailable with the reason. |
| `transcribe(sound, {language, onProgress, cancel})` | `Future<MediaTranscript>`: one segment over the whole sound with every utterance. A typed `MediaException` with the reason when refused, the system's error by name when the recognition fails, `MediaUnsupported` for another language or format, `TomOperationCancelled` when cancelled. One call at a time. |
| `dispose()` | Ends the transcriber after the call under way. |
