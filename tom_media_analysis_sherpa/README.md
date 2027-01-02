# tom_media_analysis_sherpa

> **Attribution.** The Tom Framework is developed by Peter Nicolai Alexis Kyaw.
> These packages are BSD-3-Clause licensed.

Audio analysis on the device with models over sherpa-onnx: where speech is,
who speaks when, and which sounds a recording holds; on macOS, Windows,
Linux, iOS, Android and in the browser (sound events excepted there).
Implementations of `tom_media_analysis`'s `MediaSpeechDetector`,
`MediaSpeakerAnalyzer` and `MediaSoundEventAnalyzer`: no sound leaves the
device.

## Features

- **Speech stretches** (`SherpaSpeechDetector`): Silero VAD streamed over
  the sound, at the settings the design measured (F1 0.92-0.98 on the
  fixtures).
- **Who speaks when** (`SherpaSpeakerAnalyzer`): pyannote segmentation 3.0
  with 3D-Speaker CAM++, clustered over the whole sound; the number of
  speakers when the application knows it, a threshold when it does not;
  speakers named `S1`, `S2`, … in the order they speak. In the browser
  through sherpa-onnx's JavaScript wrapper. `MediaTranscript.withSpeakers`
  (`tom_media_model`) joins the turns with a transcript's segments by
  overlap.
- **Sound events** (`SherpaSoundEventAnalyzer`): CED mini over the 527
  classes of AudioSet in ten-second windows, each class keeping its highest
  probability. Unavailable in the browser, with the reason: sherpa-onnx's
  WebAssembly build has no audio tagging.
- **The catalogue** (`SherpaAnalysisModels`): the models as the sherpa-onnx
  project's release files, with size, SHA-256 and licence, fetched by
  `tom_media_model_store` on the application's call.
- **Off the UI thread**: the engine runs in an isolate, or in a Web Worker in
  the browser (`tom_media_sherpa`); every call takes progress and a
  cancellation token.

The signal figures (loudness, peaks, waveform, spectrogram) need no model:
they are `tom_media_analysis_dart`'s.

## Installation

Add it from pub.dev:

```yaml
dependencies:
  tom_media_analysis_sherpa: ^0.2.1
  tom_media_model_store: ^0.1.0
```

Inside the Tom workspace the packages are taken by path (`path: ../tom_media_analysis_sherpa`).

## Quick start

```dart
import 'package:tom_media_analysis_sherpa/tom_media_analysis_sherpa.dart';
import 'package:tom_media_model_store/io.dart';

Future<void> meeting(String folder, Stream<AudioChunk> Function() sound,
    MediaTranscript transcript) async {
  final MediaModelStore models = folderModelStore(folder);
  final SherpaSpeakerAnalyzer speakers = await SherpaSpeakerAnalyzer.open(
    segmentation: await models.fetch(SherpaAnalysisModels.speakerSegmentation),
    embedding: await models.fetch(SherpaAnalysisModels.speakerEmbedding),
  );
  final List<SpeakerTurn> turns = await speakers.separate(sound(), speakers: 3);
  print(transcript.withSpeakers(turns).toText());

  final SherpaSoundEventAnalyzer events = await SherpaSoundEventAnalyzer.open(
    await models.fetch(SherpaAnalysisModels.cedMini),
  );
  for (final SoundEvent e in await events.tag(sound())) {
    print('${e.name} ${(e.probability * 100).round()} %');
  }
  await speakers.dispose();
  await events.dispose();
}
```

`sound` is 16 kHz mono, as `tom_media_extract_platform` gives it from any
recording or video. In the browser `browserModelStore()` from
`tom_media_model_store/web.dart` takes the place of `folderModelStore`,
with a `baseUrl` serving the release files with CORS headers (GitHub's
release downloads send none). Show the models' licences on the
application's licence page: `models.licences()`.

The example application [example/](example/) analyses a fixture on screen
(the figures, `MediaWaveformView` with the speech and the speakers marked,
`MediaSpectrogramView`, the sound events) and runs the check of every
fixture on any device.

## Accuracy

Measured by the example's check on the media probe's fixtures (FLEURS and
LibriSpeech speech, generated music), each held to the design's
measurement (§7 of [media_measurements.md](../doc/media_measurements.md)):

| Analysis | Measure | Bound |
| --- | --- | --- |
| Speech stretches | F1 over 10 ms frames | per fixture, the design's 0.92-0.98 less 0.03; under 1 s found in music |
| Who speaks when | diarization error rate, no collar | per fixture, the design's 19.8-51 % plus 3 points; told two speakers, `en_dialogue` finds two |
| Transcript joined with the speakers | segments carrying the marked speaker | at least 55 % (the design: 67 %) |
| Sound events | the obvious class first | Speech, Music, Sine wave; Speech in the first two where noise is mixed in |

Who speaks when undercounts similar voices: among five or six women
reading in turn the clustering finds two or three. Give the number of
speakers where it is known.

## Verified

The example's check, every fixture read by the platform's own decoder
(each one a FLAC file), held to the bounds above:

| Platform | Machine | Result |
| --- | --- | --- |
| macOS | mbp | all |
| iOS | simulator on mbp | all |
| Android 14 | emulator on legiondary01 | all |
| Android 16 | emulator on legiondary01 | all |
| Windows | legiondary01 | all |
| Linux | bigbeast | all |
| Web | Chrome | all; sound events unavailable in the browser |

The native platforms give the same figures; Chrome reads FLAC through Web
Audio and its loudness differs by up to 0.1 LU, within the bounds.

## Documentation

- [doc/analysis_sherpa_guide.md](doc/analysis_sherpa_guide.md): the three
  analyzers, the models, the browser, joining with a transcript, and the
  check.
- [doc/api/api_summary_index.md](doc/api/api_summary_index.md): the API
  summary.

## Licence check

Every package this one brings into an application, with its licence
(`flutter pub deps --no-dev`, the `LICENSE` file of each, 2026-12-07); none
is GPL, AGPL or LGPL:

| Package | Version | Licence |
| --- | --- | --- |
| `tom_media_sherpa`, `tom_media_analysis`, `tom_media_model`, `tom_media_model_store`, `tom_basics` | 0.2.0, 0.1.0, 0.1.1, 0.1.0, 3.5.0 | BSD-3-Clause |
| `sherpa_onnx` and its platform packages | 2.0.3 | Apache-2.0; the native libraries bundle ONNX Runtime (MIT) |
| the rest | | as listed in `tom_media_sherpa`'s README: BSD-3-Clause, MIT, Apache-2.0 |

The models of its catalogue, none bundled, each fetched on the
application's call:

| Model | Licence | What the application must do |
| --- | --- | --- |
| Silero VAD (`tom_media_sherpa`) | MIT | keep the licence notice |
| pyannote segmentation 3.0 (int8, exported by sherpa-onnx) | MIT | keep the licence notice |
| 3D-Speaker CAM++ (VoxCeleb) | Apache-2.0 | keep the licence notice |
| CED mini (int8, exported by sherpa-onnx) | Apache-2.0 | keep the licence notice |

## License

BSD 3-Clause. See [LICENSE](LICENSE).
