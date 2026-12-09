# The media model

How the values of `tom_media_model` are meant to be used, and the rules
their JSON follows. The symbols themselves are listed in
[api/api_summary_media_model.md](api/api_summary_media_model.md).

## Who uses it

| Package | What it does with the model |
| --- | --- |
| `tom_media_capture`, `tom_media_extract`, `tom_media_transcribe`, `tom_media_analysis` | declare the interfaces of a capability over these values |
| the implementation packages | produce and consume the values |
| `tom_media_ui` | draws them: a level, a waveform, a transcript |
| an application | passes them from one capability to the next, stores them as JSON |

The packages of the group never depend on each other; they meet in these
values. An extractor yields `Stream<AudioChunk>`, which a transcriber and an
analyzer take; a recorder yields a `MediaRecording` whose `source` an
extractor takes.

## Sources

A `MediaSource` is one of three, and a `switch` over it is exhaustive:

| Source | Holds | Typical origin |
| --- | --- | --- |
| `MediaSource.file(path)` | a path | a file on disk, a recording on a native platform |
| `MediaSource.bytes(bytes, name:, mimeType:)` | the data | an upload, a download, a WAV written in a browser |
| `MediaSource.url(uri, mimeType:)` | a URL | a blob URL of a recording in a browser, a file on a server |

An implementation that cannot take one of them says so with
`MediaUnsupported`; it does not guess. `label` is a name to show.

## Sound in chunks

Sound is exchanged as a stream of `AudioChunk`s so that an hour of sound is
never in memory at once.

- A chunk holds 32-bit float samples between -1 and 1, the channels of each
  frame one after the other (interleaved), its `PcmFormat`, and `start`, the
  time it begins at in its source.
- The chunks of one stream follow each other without gap or overlap: each
  starts at the `end` of the one before. A range is exact to the sample.
- A stream ends where the sound ends. The duration a container states
  (`MediaInfo.duration`) need not be exact, so code reads to the end of the
  stream and does not count on the duration.
- `AudioChunk.fromInt16Bytes` and `toInt16Bytes` convert from and to the
  16-bit little-endian samples platforms hand out; `toMono` averages the
  channels; `channel(i)` takes one out.
- `PcmFormat.speech` is 16 kHz mono, what speech models take.

## Frames

A `MediaFrame` says the time of the frame it is, which with `exact: false`
is the key frame the platform chose and not the time asked for. `width` and
`height` are the picture as shown, rotation applied.

## Recording

Settings say what is asked for; the `MediaRecording` says what was recorded.
A microphone with one channel records one channel whatever was asked, and a
browser records WebM where a phone records MP4: code that goes on with a
recording reads `mimeType`, `sampleRate`, `channels`, `width` and `height`
from the recording. Video settings name a size in pixels, not a preset.

`AudioLevel.meter()` maps a level in dBFS onto 0 to 1 over a range of
60 dB, for a level meter.

## Transcripts

A `MediaTranscript` is a list of `TranscriptSegment`s in order, the language
as a BCP 47 tag where it is known, and the engine that made it.

| Field of a segment | Meaning |
| --- | --- |
| `start`, `end` | the stretch of the sound |
| `text` | what is said |
| `confidence` | 0 to 1, where the engine gives one |
| `words` | each word with its start, and where given its end and confidence; empty when the engine gives no word times |
| `speaker` | a label of a speaker analysis; null when not known |

Exports:

- `toText()`: a segment a line, the speaker in front where it changes.
- `toSrt()`: SubRip. Numbered cues, `HH:MM:SS,mmm --> HH:MM:SS,mmm`, the
  speaker in front of the text.
- `toWebVtt()`: the `WEBVTT` header, cues with a dot before the
  milliseconds, the speaker as a voice span (`<v S1>`), and `<`, `>` and the
  ampersand written as entities.

In both subtitle formats a cue's text is trimmed, blank lines inside it are
removed and an arrow (`-->`) is written `->`, since either would end or break
the cue.

`withSpeakers(turns)` gives each segment the speaker whose turns overlap it
longest, several turns of one speaker counted together; a segment that
overlaps no turn keeps the speaker it had. Speakers are told apart, not
identified: the labels are those of the analysis (`S1`, `S2`).

## What a file is

A platform records what its device has: a mono microphone records mono, a
browser records WebM, a codec may pick another sample rate. A recorder
therefore reads its result back with `readMediaHeader`, which takes a
`MediaByteReader` and gives `MediaHeaderFacts`: the container, the codecs,
the duration, the sound's rate and channels, the picture's size.

| Container | What is read |
| --- | --- |
| WAV | format, channels, rate; the duration from the data's length (a writer that died before it wrote the length is read to the end of the file) |
| MP4, M4A, MOV | the movie box, before or after the data: duration, the sound's codec, channels and rate, the picture's codec and display size |
| FLAC | the stream information: rate, channels, duration |
| Ogg | Opus's identification header and the last page's position: channels, rate, duration |
| WebM, Matroska | named; nothing more is read |

The default entry point reads bytes in memory (`MemoryMediaByteReader`);
`package:tom_media_model/io.dart` adds `FileMediaByteReader`, which reads a
file piece by piece without loading it.

## Analysis results

| Value | Holds |
| --- | --- |
| `AudioAnalysis` | duration, `peakDbfs`, `rmsDbfs`, optionally `truePeakDbtp`, `loudness`, and for display a `waveform` and a `spectrogram` |
| `Loudness` | EBU R128: `integrated` and `shortTermMax` in LUFS, `range` in LU; null where the sound is too short or too quiet for the figure |
| `Waveform` | the lowest and highest sample of each of a fixed number of buckets |
| `Spectrogram` | columns over time, each with the level in dB of every frequency band, the lowest first, the bands spaced logarithmically from `minHz` to `maxHz` |
| `MusicAnalysis` | duration, a `tempo` and a `key`, either null where the sound has none |
| `MusicTempo` | `bpm`, its `alternative` (the half or double) and a `confidence` from 0 to 1 |
| `MusicKeyEstimate` | the `key`, the second choice, `alternative`, and a `confidence` from 0 to 1 (how far the key stands above every unrelated key: its fifths, relative and parallel key are not counted against it), null where the analyzer gives none |
| `MusicKey` | a tonic (pitch class 0 to 11, 0 = C) and a `MusicMode`, `major` or `minor`; `name` is `C`, `A#m` and so on, `parse` reads such a name (flats too), `relative` gives the relative major or minor; JSON `{tonic: "A#", mode: "minor"}` |
| `TimeSpan` | a stretch of time, for instance of speech; `overlap` gives the time two share |
| `SpeakerTurn` | a stretch and the label of who speaks |
| `SoundEvent` | a kind of sound by the model's name for it and a probability |

## How far a result is right

Three measures compare a result with what is known to be right, for
comparing engines and holding them to a bound:

| Function | Compares |
| --- | --- |
| `wordErrorRate(reference, hypothesis)` | a transcript's text with the text that was said: substitutions, deletions and insertions over the reference's words, both read by `comparableWords` (lower case, letters, digits, apostrophes inside a word) |
| `spanAgreement(found, marked, length)` | stretches found, for instance of speech, with marked ones over 10 ms frames: `precision`, `recall` and `f1` |
| `diarizationError(found, marked, speech, length)` | speaker turns with marked turns inside the marked speech, without a collar: `rate` (missed speech, false alarm and wrong speaker over the speech), `speakersFound`, and the `mapping` of each speaker found to the marked one it overlaps most |

```dart
final double wer = wordErrorRate(referenceText, transcript.toText());
final DiarizationError der = diarizationError(turns, markedTurns, speech, length);
```

## Capabilities and errors

Every implementation answers `capabilities()` with a `MediaCapability` (or a
subclass that adds what it offers) before anything is started:

```dart
final can = await recorder.capabilities();
if (!can.available) {
  show(can.reason);       // in words, for the user
  return;
}
```

A call made anyway fails with the typed error `can.ensure()` would throw.
The errors are sealed, so a `switch` handles all of them:

| Error | Code | When |
| --- | --- | --- |
| `MediaPermissionRefused` | `permissionRefused` | the microphone, the camera or speech recognition was refused or withdrawn |
| `MediaNoDevice` | `noDevice` | no microphone, no camera, or the one named is gone |
| `MediaUnsupported` | `unsupported` | the platform cannot read this file or has no codec for it |
| `MediaUnavailable` | `unavailable` | the capability does not exist on this platform, or what it needs is not installed |
| `MediaFailed` | `failed` | the operation started and the platform reported a failure |

`message` is for a user; `detail` carries the platform's own reason
unchanged where it gave one.

## Cancellation and progress

Every call that takes time accepts a `TomCancellationToken` and ends with
`TomOperationCancelled` when it is cancelled; both come from `tom_basics`
and are exported by this package. `MediaProgress` carries the media time
done, the total where it is known (then `fraction` is between 0 and 1) and
a note where an operation has stages.

## JSON

Every value has `toJson()` and a `fromJson` constructor; reading what was
written gives an equal value.

- Keys have a fixed order; a null field is left out.
- A `Duration` is whole milliseconds under a key ending in `Ms`
  (`startMs`, `durationMs`).
- Bytes are base64. Samples and levels are base64 of 32-bit little-endian
  floats.
- An enum is its name.
- A source, an error and a capability carry what tells their kind apart
  (`kind`, `code`, `available`).
- Reading fails with `MediaJsonException` (a `FormatException`) that names
  the key: `missing "sampleRate"`, `"id" is int, expected String`.

A transcript with one segment and a speaker:

```json
{
  "engine": "sherpa-onnx parakeet-v3",
  "language": "en",
  "segments": [
    {
      "startMs": 400,
      "endMs": 2100,
      "speaker": "S1",
      "text": "Good morning.",
      "words": [{"startMs": 400, "endMs": 700, "text": "Good"}]
    }
  ]
}
```
