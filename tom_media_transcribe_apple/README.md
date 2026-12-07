# tom_media_transcribe_apple

> **Attribution.** The Tom Framework is developed by Peter Nicolai Alexis Kyaw.
> These packages are BSD-3-Clause licensed.

Transcripts with Apple's Speech framework on macOS and iOS, on the device
only. An implementation of `tom_media_transcribe`'s `MediaTranscriber` that
needs no model download: it uses the recognizer the system has for a
locale.

## Features

- **On the device, or not at all.** Every request requires on-device
  recognition; a locale whose recognizer does not run on the device is
  refused, and nothing is sent to Apple's servers (`sendsAudio` is false).
- **The system's reason.** `capabilities()` says why the recognizer cannot
  be used: the permission refused or restricted, no recognizer for the
  locale, not on the device, or not available now (on macOS, Dictation
  switched off). A failed recognition is a typed `MediaException` with the
  system's message.
- **Every utterance kept.** The recognizer finishes one result per stretch
  of speech; each is a segment with its words, their start and end, and
  their confidence (the segment's is their mean).
- **From a stream.** The Speech framework reads files, not samples: the
  chunks are written to a temporary 16 kHz WAV file the recognizer reads,
  deleted when the transcript is done. A token cancels while reading or
  recognizing.

## Installation

Add it from pub.dev:

```yaml
dependencies:
  tom_media_transcribe_apple: ^0.1.0
```

Inside the Tom workspace the packages are taken by path (`path: ../tom_media_transcribe_apple`).

The application's `Info.plist` (macOS and iOS) gives the reason for the
permission:

```xml
<key>NSSpeechRecognitionUsageDescription</key>
<string>Transcribes the recordings you choose, on this device.</string>
```

On macOS, Dictation must be switched on in System Settings, and macOS shows
the permission dialog only to an application started as one (from the
Finder, the Dock or `open`), not to a binary started from a terminal.

## Quick start

```dart
import 'package:tom_media_transcribe_apple/tom_media_transcribe_apple.dart';

Future<MediaTranscript?> transcript(Stream<AudioChunk> sound) async {
  final MediaTranscriber transcriber = AppleTranscriber(locale: 'de-DE');
  final can = await transcriber.capabilities();
  if (!can.available) {
    print(can.reason);
    return null;
  }
  return transcriber.transcribe(sound); // 16 kHz mono chunks
}
```

The example application [example/](example/) transcribes the speech
fixtures and checks each word error rate.

## Accuracy

Measured on macOS with the FLEURS fixtures (word error rate): English clean
11 %, noisy 28 %, two speakers 18 %; German clean 14 %, noisy 30 %, two
speakers 41 %. The recognizer drops words in noise and at the start of each
utterance; for accuracy, `tom_media_transcribe_sherpa` with Parakeet is
better, at the cost of a download.

## Documentation

- [doc/transcribe_apple_guide.md](doc/transcribe_apple_guide.md): how a
  transcript is made, permissions, the errors.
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

The native code is this package's own Swift over Apple's Speech and
AVFoundation frameworks, which are part of the system. No model is
downloaded or bundled.

## License

BSD 3-Clause. See [LICENSE](LICENSE).
