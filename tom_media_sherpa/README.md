# tom_media_sherpa

> **Attribution.** The Tom Framework is developed by Peter Nicolai Alexis Kyaw.
> These packages are BSD-3-Clause licensed.

The sherpa-onnx engine as the Tom media packages use it, shared by
`tom_media_transcribe_sherpa` and `tom_media_analysis_sherpa`. An
application seldom uses it directly: it chooses one of those, and this
package comes with it.

## Features

- **One engine, started once, off the UI thread.** `SherpaEngine.start()`
  starts sherpa-onnx once per application. Its calls take seconds and run
  where they block nothing: in an isolate of their own on macOS, Windows,
  Linux, iOS and Android, in a Web Worker in the browser. The plugin
  registers the right one; no import picks it.
- **Models by their paths.** A recognizer (Whisper, a NeMo transducer such
  as Parakeet) or a voice activity detector is opened from the paths
  `tom_media_model_store` gives: files on disk, or in the browser's
  origin-private file system, read by the worker.
- **Speech stretches.** `SpeechStretcher` cuts sound into stretches of
  speech with Silero VAD: at most 25 s each, widened by 0.25 s on both
  sides, as a recognizer or an analyzer takes them.
- **Who speaks when.** `openDiarizer` separates the speakers of a whole
  recording with pyannote's segmentation and a speaker embedding model
  (for `tom_media_analysis_sherpa`): turns with their start, end and
  speaker, the number of speakers given or found.
- **Sound events.** `openTagger` names the sounds of up to ten seconds
  with CED (the 527 classes of AudioSet, for `tom_media_analysis_sherpa`).
  Not in the browser: sherpa-onnx's WebAssembly build has no audio
  tagging, which `tagsSoundEvents` says and `openTagger` reports as
  `MediaUnavailable`.
- **Level evening.** Sentences of one recording can differ by more than
  20 dB, and the detector then misses the quiet ones. `LevelEvener` raises
  speech that is too quiet to within 12 dB of −20 dBFS before the detector
  sees it, measuring only speech that stands above the noise between words;
  speech at a good level or louder is left exactly as it is.
  The recognizer gets the sound as it was.
- **The detector's model.** `sileroVad` is its catalogue entry for the
  model store, with its licence.
- **The browser's repairs.** `sherpa_onnx` 2.0.3's web half finds none of
  its classes after loading and passes a view's whole buffer for its
  samples; the worker evaluates the wrappers with their classes made global,
  always passes samples as their own array, and separates speakers over
  the wrapper's own class, which its Dart layer refuses on the web.
- **A fake.** `testing.dart` has `FakeSherpaEngine`: a detector by
  amplitude and scripted recognitions.

## Installation

Add it from pub.dev:

```yaml
dependencies:
  tom_media_sherpa: ^0.2.0
```

Inside the Tom workspace the packages are taken by path (`path: ../tom_media_sherpa`).

The engine adds its binaries to an application: on macOS 66 MB, on Android
85 MB for all four ABIs, in the browser 16 MB of WebAssembly.

## Quick start

```dart
import 'package:tom_media_model_store/io.dart';
import 'package:tom_media_sherpa/tom_media_sherpa.dart';

Future<void> stretches(String folder, Stream<AudioChunk> sound) async {
  final store = folderModelStore(folder);
  final vad = await store.fetch(sileroVad);
  final engine = await SherpaEngine.start();
  final stretcher = await openSpeechStretcher(engine, vad);
  await for (final s in stretcher.stretches(sound)) {
    print('speech from ${s.start} to ${s.end}');
  }
  await engine.dispose();
}
```

`sound` is 16 kHz mono (`sherpaFormat`), as `tom_media_extract_platform`
gives it. The whole example is
[example/tom_media_sherpa_example.dart](example/tom_media_sherpa_example.dart).

## Documentation

- [doc/sherpa_guide.md](doc/sherpa_guide.md): where the engine runs, the
  request protocol both backends serve, the detector, the level evening
  and the repairs of the browser half.
- [doc/api/api_summary_index.md](doc/api/api_summary_index.md): the API
  summary.

## Licence check

Every package this one brings into an application, with its licence
(`flutter pub deps --no-dev`, the `LICENSE` file of each, 2026-12-01); none
is GPL, AGPL or LGPL:

| Package | Version | Licence |
| --- | --- | --- |
| `sherpa_onnx` and its platform packages (`sherpa_onnx_macos`, `_ios`, `_linux`, `_windows`, `_android_arm64`, `_android_armeabi`, `_android_x86`, `_android_x86_64`, `_web`) | 2.0.3 | Apache-2.0; the native libraries bundle ONNX Runtime (MIT) |
| `tom_media_model`, `tom_media_model_store`, `tom_basics` | 0.1.1, 0.1.0, 3.4.0 | BSD-3-Clause |
| `flutter`, `flutter_web_plugins`, `sky_engine`, `web`, `async`, `characters`, `collection`, `crypto`, `ffi`, `fixnum`, `http`, `http_parser`, `meta`, `path`, `source_span`, `stack_trace`, `string_scanner`, `term_glyph`, `typed_data`, `vector_math`, `yaml_edit` | | BSD-3-Clause |
| `archive` | 4.7.1 | MIT; its bzip2 after libbzip2 (bzip2 licence, BSD-style) |
| `posix`, `uuid`, `yaml` | 6.5.4, 4.6.0, 3.1.4 | MIT |
| `material_color_utilities` | 0.13.0 | Apache-2.0 |

The model of its catalogue:

| Model | File | Licence |
| --- | --- | --- |
| Silero VAD | `silero_vad.onnx`, 0.6 MB, from sherpa-onnx's `asr-models` release | MIT (Silero Team) |

No model is bundled; the store fetches it on the application's call.

## License

BSD 3-Clause. See [LICENSE](LICENSE).
