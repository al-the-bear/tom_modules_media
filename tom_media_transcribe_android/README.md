# tom_media_transcribe_android

> **Attribution.** The Tom Framework is developed by Peter Nicolai Alexis Kyaw.
> These packages are BSD-3-Clause licensed.

Transcripts with Android's `SpeechRecognizer` over a file (Android 13 and
later), on the device only. An implementation of `tom_media_transcribe`'s
`MediaTranscriber`, offered as an option beside the sherpa-onnx engine,
never as the default: most devices have no on-device speech pack for most
languages.

## Features

- **On the device, or refused.** Only the on-device recognizer is used, and
  only for a locale whose on-device pack is installed
  (`checkRecognitionSupport`); the network service never is
  (`sendsAudio` is false).
- **The system's reason.** `capabilities()` says why not: Android older
  than 13, no on-device recognizer, the language's pack not installed (it
  can be downloaded in the system's settings), or the language not
  supported. A failed recognition passes the system's error on, by name.
- **From a stream.** The recognizer takes a file descriptor of 16-bit
  samples (`EXTRA_AUDIO_SOURCE`); the chunks are written to a temporary file
  that is deleted when the transcript is done.
- **One segment.** The recognizer reports text per utterance and no times:
  the transcript is one segment over the whole sound holding every
  utterance.

## Installation

Add it from pub.dev:

```yaml
dependencies:
  tom_media_transcribe_android: ^0.1.0
```

Inside the Tom workspace the packages are taken by path (`path: ../tom_media_transcribe_android`).

It needs no permission of its own: it records nothing.

## Quick start

```dart
import 'package:tom_media_transcribe_android/tom_media_transcribe_android.dart';

Future<String?> text(Stream<AudioChunk> sound) async {
  final MediaTranscriber transcriber = AndroidTranscriber(locale: 'de-DE');
  final can = await transcriber.capabilities();
  if (!can.available) {
    print(can.reason); // e.g. the on-device pack for de-DE is not installed
    return null;
  }
  return (await transcriber.transcribe(sound)).toText();
}
```

The example application [example/](example/) shows what the device offers
for English and German.

## Documentation

- [doc/transcribe_android_guide.md](doc/transcribe_android_guide.md): how a
  transcript is made, when it is refused, the errors.
- [doc/api/api_summary_index.md](doc/api/api_summary_index.md): the API
  summary.

## Licence check

Every package this one brings into an application, with its licence
(`flutter pub deps --no-dev`, the `LICENSE` file of each, 2026-12-01); none
is GPL, AGPL or LGPL:

| Package | Version | Licence |
| --- | --- | --- |
| `tom_media_transcribe`, `tom_media_model`, `tom_basics` | 0.1.0, 0.1.1, 3.4.0 | BSD-3-Clause |
| `flutter`, `sky_engine`, `web`, `async`, `characters`, `collection`, `crypto`, `fixnum`, `http`, `http_parser`, `meta`, `path`, `source_span`, `stack_trace`, `string_scanner`, `term_glyph`, `typed_data`, `vector_math`, `yaml_edit` | | BSD-3-Clause |
| `uuid`, `yaml` | 4.6.0, 3.1.4 | MIT |
| `material_color_utilities` | 0.13.0 | Apache-2.0 |

The native code is this package's own Kotlin over Android's
`android.speech` API, part of the system. No model is downloaded or
bundled; the on-device pack is the system's.

## License

BSD 3-Clause. See [LICENSE](LICENSE).
