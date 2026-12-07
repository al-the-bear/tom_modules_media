# tom_media_transcribe

> **Attribution.** The Tom Framework is developed by Peter Nicolai Alexis Kyaw.
> These packages are BSD-3-Clause licensed.

The transcript API of the Tom media packages: what an application turns
sound into a transcript through. It holds the interface and no engine, so
depending on it brings no model and no binary. The engines are packages of
their own, and an application names the ones it wants. The repository's
README says which packages exist.

## Features

- **One interface for every engine.** `MediaTranscriber.transcribe` takes
  sound as a stream of chunks and gives a `MediaTranscript`: segments with
  times and, where the engine gives them, words, confidence and the
  language.
- **An engine describes itself.** `TranscriberDescription` says the format
  the engine takes, the languages it understands, whether it detects the
  language, whether transcripts carry word times and a confidence, and
  `sendsAudio`: whether the sound leaves the device. An application reads it
  before it uses the engine.
- **Capabilities first.** `capabilities()` says whether the engine can be
  used here and now: the model is there, the permission is given, the
  platform has it.
- **Long sound, progress, cancellation.** The sound is worked through as it
  streams in; `onProgress` is told, a token cancels.
- **A fake.** `testing.dart` has `FakeTranscriber`.

## Installation

Add it from pub.dev, together with the implementation an application chooses:

```yaml
dependencies:
  tom_media_transcribe: ^0.1.0
```

Inside the Tom workspace the packages are taken by path (`path: ../tom_media_transcribe`).

## Quick start

```dart
import 'package:tom_media_transcribe/tom_media_transcribe.dart';

Future<String?> subtitles(
  MediaTranscriber transcriber,
  Stream<AudioChunk> sound,
) async {
  final about = transcriber.description;
  if (about.sendsAudio) {
    return null; // ask the user first
  }
  final can = await transcriber.capabilities();
  if (!can.available) {
    print(can.reason);
    return null;
  }
  final MediaTranscript transcript = await transcriber.transcribe(
    sound, // chunks in about.inputFormat
    onProgress: (p) => print(p.done),
  );
  return transcript.toSrt();
}
```

The whole example is
[example/tom_media_transcribe_example.dart](example/tom_media_transcribe_example.dart).

## Documentation

- [doc/transcribe_guide.md](doc/transcribe_guide.md): the contract of a transcriber, for applications and for engines.
- [doc/api/api_summary_index.md](doc/api/api_summary_index.md): the API
  summary.

## License

BSD 3-Clause. See [LICENSE](LICENSE).
