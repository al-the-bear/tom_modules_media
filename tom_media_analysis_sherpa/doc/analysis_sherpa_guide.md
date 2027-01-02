# Audio analysis over sherpa-onnx

`tom_media_analysis_sherpa` runs three kinds of analysis on the device
with models over sherpa-onnx: where speech is, who speaks when, and which
sounds a recording holds. This guide says how each works, which models it
runs, what the browser can do, how speakers join a transcript, and how the
example checks it all.

## The sound they take

Every analyzer takes a stream of `AudioChunk`s at 16 kHz (`inputFormat`,
`PcmFormat.speech`); more channels are averaged, any other rate is refused
with `MediaUnsupported` naming `PcmFormat.speech`, and a sample that is
not a finite number with `MediaFailed` naming where it is: sherpa-onnx
aborts the whole process on one ("mel energy is nan") instead of failing
the call. An extractor gives that format from any recording or video:

```dart
final Stream<AudioChunk> sound = PlatformMediaExtractor().audio(source);
```

The stream is consumed once: an analysis that needs the sound twice asks
the extractor twice.

## The engine and the calls

The analyzers run on `tom_media_sherpa`'s engine: an isolate on macOS,
Windows, Linux, iOS and Android, a Web Worker in the browser. One engine
serves every analyzer and transcriber an application opens; pass it as
`engine:` to share it, or leave it out and the analyzer starts the
platform's engine (which `SherpaEngine.start` starts once).

Each analyzer loads its models on the first call, or at once through
`open`; a load that fails is tried again on the next call. Calls on one
analyzer are served one after another. `capabilities()` loads and says
whether the analyzer works here, with the reason when it does not.
Progress reports the time read; a cancelled token stops the call with
`TomOperationCancelled`. `dispose()` frees the models (not a shared
engine).

## Speech stretches

`SherpaSpeechDetector` streams Silero VAD over the sound and returns the
stretches of speech, sorted, as `TimeSpan`s. Its default settings
(`defaultSettings`) are the ones the design measured: a stretch ends after
0.3 s of silence, is at least 0.1 s long and is cut at 30 s. It holds no
more than the detector's window of the sound, so an hour is detected in
the memory a minute takes.

The stretches are what Silero marks, with no margins and no level evening.
For cutting sound into pieces to transcribe, `tom_media_sherpa`'s
`SpeechStretcher` adds both; the transcriber uses it.

## Who speaks when

`SherpaSpeakerAnalyzer` runs sherpa-onnx's speaker diarization: pyannote
segmentation 3.0 finds speech and speaker changes in ten-second windows,
3D-Speaker CAM++ gives each piece a voice embedding, and the embeddings are
clustered over the whole sound. It therefore collects the stream (64 kB
per second of 16 kHz sound) and separates once the stream ends.

- **The number of speakers.** `separate(sound, speakers: n)` forms exactly
  `n` clusters. Without it, a threshold (0.5, the constructor's
  `threshold`; lower finds more) decides, and similar voices are merged:
  among five or six women reading FLEURS sentences in turn it finds two or
  three. Told two speakers, the `en_dialogue` fixture's error falls from
  30 % to 8 %.
- **Names.** Turns are sorted by start and the speakers named `S1`, `S2`,
  … in the order they first speak (`speakerTurnsOf`).
- **In the browser** the same models run in the Web Worker through
  sherpa-onnx's JavaScript wrapper of `OfflineSpeakerDiarization`, which
  `tom_media_sherpa`'s worker makes reachable (PR-13 of the pull-request
  list).

### Joining with a transcript

`MediaTranscript.withSpeakers(turns)` (`tom_media_model`) gives each
segment the speaker whose turns overlap it most; a segment no turn
overlaps keeps no speaker. `MediaTranscriptView` (`tom_media_ui`) then
shows the speakers, and `MediaWaveformView` marks the turns under the
wave:

```dart
final MediaTranscript transcript = await transcriber.transcribe(sound());
final List<SpeakerTurn> turns = await speakers.separate(sound());
final MediaTranscript joined = transcript.withSpeakers(turns);
```

## Sound events

`SherpaSoundEventAnalyzer` runs CED mini over the 527 classes of AudioSet.
CED takes at most ten seconds, so the stream is cut into ten-second
windows as it arrives; each class keeps the highest probability any window
gave it, and the `top` classes are returned, the most likely first. Each
window is asked for at least twenty classes, so that a class that is
everywhere second still competes. A last window shorter than a second is
left out unless it is the whole sound.

The probabilities are CED's sigmoid outputs, independent per class: speech
over music can score high for both.

**Not in the browser.** sherpa-onnx's WebAssembly build has no audio
tagging. The engine there says so (`SherpaEngine.tagsSoundEvents` is
false), `capabilities()` reports it unavailable with that reason, and
`tag` throws `MediaUnavailable`.

## The models

`SherpaAnalysisModels` names the models as the sherpa-onnx project
publishes them in its GitHub releases, each with its size, SHA-256 and
licence; `tom_media_model_store` fetches them on the application's call,
unpacks the archives as they download and keeps only the files named:

| Model | Entry | Kept | Licence |
| --- | --- | --- | --- |
| Silero VAD | `sileroVad` (from `tom_media_sherpa`) | `silero_vad.onnx`, 0.6 MB | MIT |
| pyannote segmentation 3.0 (int8) | `speakerSegmentation` | `model.int8.onnx`, 1.5 MB (of a 7.0 MB archive) | MIT |
| 3D-Speaker CAM++ (VoxCeleb) | `speakerEmbedding` | the `.onnx`, 29.6 MB | Apache-2.0 |
| CED mini (int8) | `cedMini` | `model.int8.onnx` and `class_labels_indices.csv`, 10.5 MB (of a 47.7 MB archive) | Apache-2.0 |

A store given another base URL (an application's mirror) fetches the same
names from there, and the checksums still hold. In the browser the mirror
must send CORS headers, which GitHub's release downloads do not. The
store's `licences()` gives the notices of the models fetched, for the
application's licence page.

## The check

The example application (`example/`) runs every kind of analysis over
eleven fixtures of the media probe and two stereo ones, each read by the
platform's own decoder (`tom_media_extract_platform`), and holds each
result to the design's measurement (§7 of [media_measurements.md](../../doc/media_measurements.md)):

| Analysis | Measure | Bound |
| --- | --- | --- |
| Loudness (`tom_media_analysis_dart`, 48 kHz in the file's channels) | against FFmpeg's `ebur128` | integrated and short-term within 0.4 LU, range within 0.5 LU, the tones within 0.1 LU of -23.0 LUFS |
| Speech stretches | F1 over 10 ms frames | per fixture, the design's value less 0.03; under 1 s in music |
| Who speaks when | diarization error rate over 10 ms frames, no collar, found speakers mapped by largest overlap | per fixture, the design's value plus 3 points; told two, `en_dialogue` finds two |
| Joined transcript (`TRANSCRIPT=true`, Whisper base) | segments whose speaker maps to the one marked at their middle | at least 55 % |
| Sound events | the first class | Speech, Music or Sine wave; Speech in the first two with noise mixed in; in the browser unavailable with the reason |

```sh
cd example
flutter test integration_test -d macos --dart-define=TRANSCRIPT=true
```

Other devices take `-d <device>`; the browser a mirror
(`--dart-define=MIRROR=<url>`) and `flutter run -d chrome
--dart-define=CHECK=true`, which prints `ANALYSIS_CHECK` lines. The
results per platform are in the README.
