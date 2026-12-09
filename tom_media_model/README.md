# tom_media_model

> **Attribution.** The Tom Framework is developed by Peter Nicolai Alexis Kyaw.
> These packages are BSD-3-Clause licensed.

The values the Tom media packages exchange: a piece of media, sound as sample
chunks, a still frame, a recording, a transcript, the figures of an audio
analysis, and whether a capability is there. Plain Dart with no Flutter, no
`dart:io` and no engine, so it runs wherever Dart runs, the browser included.

It is the one package every other of the group depends on. The capability
packages declare interfaces over these values (`tom_media_capture`,
`tom_media_extract`, `tom_media_transcribe`, `tom_media_analysis`); their
implementations produce and consume them; `tom_media_ui` draws them.

## Features

- **Sources.** `MediaSource` is a file by its path, bytes in memory, or a URL
  (a recording in a browser is a blob URL). It is sealed: an implementation
  switches over the three.
- **Sound.** `PcmFormat` is a sample rate and a channel count; `AudioChunk`
  is a piece of a stream of sound with the time it starts at. Sound travels in
  chunks that follow each other without gap or overlap, so a long file is
  never held whole.
- **Pictures.** `MediaFrame` is one frame of a video with its time, its size
  and whether it is the exact frame or a key frame. `MediaInfo` holds what a
  platform says about a file.
- **Recording.** `MediaDevice`, `AudioRecordingSettings`,
  `VideoRecordingSettings`, and `MediaRecording`, which says what was
  recorded: that need not be what was asked for. `AudioLevel` is a level
  meter's value.
- **Transcripts.** `MediaTranscript` holds segments with start, end, text,
  and where the engine gives them a confidence, the words with their times and
  the speaker. It writes itself as plain text, SRT and WebVTT, and
  `withSpeakers` joins it with the turns of a speaker analysis.
- **Analysis.** `AudioAnalysis` (peak, RMS, true peak, EBU R128 `Loudness`,
  a `Waveform` and a `Spectrogram` for display), `MusicAnalysis` (a
  `MusicTempo` and a `MusicKeyEstimate`, each with its alternative and a
  confidence;
  `MusicKey` parses and names keys such as `A#m`), `TimeSpan` for
  stretches of speech, `SpeakerTurn`, `SoundEvent`.
- **Capabilities and errors.** `MediaCapability` says whether something can
  be done here, and if not, why in words and with a code. `MediaException` is
  sealed: permission refused, no device, unsupported, unavailable, failed.
- **JSON.** Every value has `toJson` and a `fromJson` that reads it back
  equal and names the key that is wrong. Durations are whole milliseconds,
  binary data is base64.
- **What a file is.** `readMediaHeader` reads a header back — WAV, MP4 and
  M4A, FLAC, Ogg Opus; WebM named — and says the container, codecs,
  duration, sound and picture size: a recorder reports what it recorded,
  not what it asked for. Bytes come from memory, or from a file through
  `package:tom_media_model/io.dart`.
- **Cancellation and progress.** `TomCancellationToken` (from `tom_basics`,
  exported here) and `MediaProgress`.

## Installation

Add it from pub.dev:

```yaml
dependencies:
  tom_media_model: ^0.2.2
```

Inside the Tom workspace the packages are taken by path (`path: ../tom_media_model`).

## Quick start

```dart
import 'package:tom_media_model/tom_media_model.dart';

const transcript = MediaTranscript(
  language: 'en',
  segments: [
    TranscriptSegment(
      start: Duration(milliseconds: 400),
      end: Duration(milliseconds: 2100),
      text: 'Good morning.',
    ),
  ],
);
const turns = [
  SpeakerTurn(
    span: TimeSpan(Duration.zero, Duration(milliseconds: 2300)),
    speaker: 'S1',
  ),
];

final withSpeakers = transcript.withSpeakers(turns);
print(withSpeakers.toSrt());     // 1 / 00:00:00,400 --> 00:00:02,100 / S1: Good morning.
print(withSpeakers.toWebVtt());  // WEBVTT, then the cue with <v S1>
final json = withSpeakers.toJson();
assert(MediaTranscript.fromJson(json) == withSpeakers);
```

The whole example is [example/tom_media_model_example.dart](example/tom_media_model_example.dart).

## Documentation

- [doc/media_model_guide.md](doc/media_model_guide.md): the values, their
  JSON forms and the rules they follow.
- [doc/api/api_summary_index.md](doc/api/api_summary_index.md): the API
  summary.

## License

BSD 3-Clause. See [LICENSE](LICENSE).
