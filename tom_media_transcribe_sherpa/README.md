# tom_media_transcribe_sherpa

> **Attribution.** The Tom Framework is developed by Peter Nicolai Alexis Kyaw.
> These packages are BSD-3-Clause licensed.

Transcripts on the device with OpenAI Whisper and NVIDIA Parakeet over
sherpa-onnx, on macOS, Windows, Linux, iOS, Android and in the browser. An
implementation of `tom_media_transcribe`'s `MediaTranscriber`: no sound
leaves the device.

## Features

- **Three models, fetched when wanted.** `SherpaSpeechModels` names
  Parakeet TDT 0.6b v3 (English and 24 European languages, word times),
  Whisper base and Whisper small (99 languages, detected) as
  `tom_media_model_store` fetches them: sherpa-onnx's release archives with
  their sizes and SHA-256, and of each file kept from them.
- **Segments with times, words where the model gives them, the language.**
  Segments are the stretches of speech Silero VAD finds (at most 25 s, the
  level evened, widened by 0.25 s); Parakeet gives the start of each word;
  Whisper detects the language or is told it.
- **Long sound.** The sound is worked through as it streams in, one
  stretch at a time; `onProgress` is told, a token cancels.
- **Off the UI thread.** The engine runs in an isolate, or in a Web Worker
  in the browser (`tom_media_sherpa`).
- **Clean text.** Whisper's labels for stretches without words
  (`(static)`, `[BLANK_AUDIO]`, `(music)`) are dropped.

## Installation

Add it from pub.dev:

```yaml
dependencies:
  tom_media_transcribe_sherpa: ^0.1.0
  tom_media_model_store: ^0.1.0
```

Inside the Tom workspace the packages are taken by path (`path: ../tom_media_transcribe_sherpa`).

## Quick start

```dart
import 'package:tom_media_model_store/io.dart';
import 'package:tom_media_transcribe_sherpa/tom_media_transcribe_sherpa.dart';

Future<String> subtitles(String folder, Stream<AudioChunk> sound) async {
  final MediaModelStore models = folderModelStore(folder);
  final LocalModel parakeet = await models.fetch(
    SherpaSpeechModels.parakeetV3,
    onProgress: (p) => print('${(p.fraction * 100).round()} %'),
  );
  final LocalModel vad = await models.fetch(sileroVad);
  final MediaTranscriber transcriber = await SherpaTranscriber.open(
    parakeet,
    vad: vad,
  );
  final MediaTranscript transcript = await transcriber.transcribe(sound);
  await transcriber.dispose();
  return transcript.toSrt();
}
```

`sound` is 16 kHz mono, as `tom_media_extract_platform` gives it from any
recording or video. In the browser `browserModelStore()` from
`tom_media_model_store/web.dart` takes the place of `folderModelStore`; it
needs a `baseUrl` serving the release files with CORS headers, which
GitHub's release downloads do not send. Show the models' licences on the
application's licence page: `models.licences()`.

The example application [example/](example/) shows a transcript in
`MediaTranscriptView` and runs the check of every fixture on any device.

## Choosing a model

Measured on the speech fixtures (FLEURS, English and German, clean, noisy,
two speakers), word error rate per fixture:

| Model | Download | On disk | English | German | Word times | Real time on a desktop |
| --- | --- | --- | --- | --- | --- | --- |
| Parakeet v3 | 487 MB | 671 MB | 3–19 % | 8–21 % | yes | 0.05–0.2 |
| Whisper small | 639 MB | 375 MB | 3–9 % | 11–27 % | no | 0.17–0.33 |
| Whisper base | 208 MB | 161 MB | 6–14 % | 20–100 % (noise) | no | 0.06–0.12 |

Parakeet on desktops and phones where its download is acceptable, Whisper
base where it is not and in the browser, Whisper small for languages
Parakeet lacks. Whisper gives no word times: sherpa-onnx's exports lack the
attention outputs they need.

## Documentation

- [doc/transcribe_sherpa_guide.md](doc/transcribe_sherpa_guide.md): the
  models, how a transcript is made, languages, progress, and the check.
- [doc/api/api_summary_index.md](doc/api/api_summary_index.md): the API
  summary.

## Licence check

Every package this one brings into an application, with its licence
(`flutter pub deps --no-dev`, the `LICENSE` file of each, 2026-12-01); none
is GPL, AGPL or LGPL:

| Package | Version | Licence |
| --- | --- | --- |
| `tom_media_sherpa`, `tom_media_transcribe`, `tom_media_model`, `tom_media_model_store`, `tom_basics` | 0.1.0, 0.1.0, 0.1.1, 0.1.0, 3.4.0 | BSD-3-Clause |
| `sherpa_onnx` and its platform packages | 2.0.3 | Apache-2.0; the native libraries bundle ONNX Runtime (MIT) |
| the rest | | as listed in `tom_media_sherpa`'s README: BSD-3-Clause, MIT, Apache-2.0 |

The models of its catalogue, none bundled, each fetched on the
application's call:

| Model | Licence | What the application must do |
| --- | --- | --- |
| NVIDIA Parakeet TDT 0.6b v3 (int8, converted by sherpa-onnx) | CC-BY-4.0 | show the attribution `ModelLicence.toText()` gives, e.g. on its licence page |
| OpenAI Whisper base, small (int8, exported by sherpa-onnx) | MIT | keep the licence notice |
| Silero VAD (`tom_media_sherpa`) | MIT | keep the licence notice |

## License

BSD 3-Clause. See [LICENSE](LICENSE).
