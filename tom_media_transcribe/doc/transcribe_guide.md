# Transcripts: the contract

What an application may rely on and what an engine implementing
`tom_media_transcribe` has to do. The symbols are listed in
[api/api_summary_media_transcribe.md](api/api_summary_media_transcribe.md);
the values (`MediaTranscript`, `AudioChunk`, `PcmFormat`,
`MediaCapability`) are those of `tom_media_model`, which this package
exports.

## The description of an engine

`MediaTranscriber.description` is read without starting anything:

| Field | Meaning |
| --- | --- |
| `engine` | the engine and model as they name themselves; a transcript carries it |
| `inputFormat` | the `PcmFormat` the engine takes sound in |
| `languages` | the languages understood, as BCP 47 tags; null when the engine takes very many |
| `detectsLanguage` | whether the engine finds the language when none is given |
| `wordTimes` | whether transcripts carry the time of each word |
| `confidence` | whether transcripts carry a confidence |
| `sendsAudio` | whether the sound leaves the device |

`understands('de-AT')` compares by the primary subtag.

**Where the sound goes is part of the description.** An engine that sends
sound to a service says `sendsAudio: true`, and an application reads that
before it uses the engine and tells its user. An engine that says `false`
keeps the sound on the device under every setting.

## Capabilities

`capabilities()` answers a `MediaCapability`: whether the engine can be used
here and now. An engine is unavailable with a reason in words when its model
is not there, when a permission is refused or a system setting is off, or
when the platform does not have it. `transcribe` on an unavailable engine
throws the typed error of that reason.

## Transcribing

```dart
final transcript = await transcriber.transcribe(
  sound,
  language: 'de',
  onProgress: show,
  cancel: token,
);
```

- `sound` is a stream of `AudioChunk`s in `description.inputFormat`, from
  the start of the recording, each chunk following the one before. An
  extractor yields exactly that: `extract.audio(source, format:
  transcriber.description.inputFormat)`.
- `language` sets the language. With null the engine detects it where
  `detectsLanguage` is true, and uses its default where not. A language the
  engine does not understand is refused with `MediaUnsupported`.
- The transcript's segments are in order and carry times in the sound's own
  clock. `words` is empty where `wordTimes` is false.
- `onProgress` is told the time worked through. Cancelling ends the call
  with `TomOperationCancelled`.
- `dispose()` releases the engine and its model.

## Testing with the fake

`package:tom_media_transcribe/testing.dart` exports the API and
`FakeTranscriber`, which recognises nothing:

```dart
final transcriber = FakeTranscriber(
  transcript: const MediaTranscript(
    language: 'en',
    segments: [
      TranscriptSegment(
        start: Duration.zero,
        end: Duration(seconds: 2),
        text: 'Good morning.',
      ),
    ],
  ),
);
```

It reads the sound to its end (so progress and cancellation behave as with
an engine), refuses sound in another format and a language its description
does not name, and answers `transcript`, or what `answer` makes from the
length heard. `heard` and `languages` record the calls.
