# tom_media_extract

> **Attribution.** The Tom Framework is developed by Peter Nicolai Alexis Kyaw.
> These packages are BSD-3-Clause licensed.

The extraction API of the Tom media packages: what an application reads a
media file through to get its facts, its sound and its pictures. It holds
the interface and no implementation, so depending on it brings no platform
code. The implementation over each platform's own decoders is a package of
its own (`tom_media_extract_platform`). The repository's README says which
packages exist.

## Features

- **Facts.** `info` gives what the platform says about a file: duration,
  tracks, codecs, size.
- **Sound as a stream.** `audio` yields the sound in the sample rate and
  channel count asked for, as chunks that follow each other without gap or
  overlap, exact to the sample, for the whole file or a range. A long file
  is never held whole.
- **Sound as a file.** `audioToWav` writes a 16-bit WAV file, or gives
  bytes where there are no files (a browser).
- **Frames.** `frame` gives the frame shown at a time, or the nearest key
  frame, which is faster; `frames` streams several with the file kept open;
  `thumbnails` gives a strip to scrub along.
- **Nothing fails silently.** A file or codec the platform cannot read
  fails with `MediaUnsupported` and the platform's own reason.
- **Progress and cancellation** on every call that takes time.
- **A fake.** `testing.dart` has `FakeMediaExtractor`.

## Installation

Add it from pub.dev, together with the implementation an application chooses:

```yaml
dependencies:
  tom_media_extract: ^0.1.0
```

Inside the Tom workspace the packages are taken by path (`path: ../tom_media_extract`).

## Quick start

```dart
import 'package:tom_media_extract/tom_media_extract.dart';

Future<void> read(MediaExtractor extract, MediaSource source) async {
  final MediaInfo info = await extract.info(source);
  print('${info.duration}, ${info.videoCodec}, ${info.audioCodec}');

  await for (final AudioChunk chunk in extract.audio(
    source,
    format: PcmFormat.speech,
  )) {
    // hand the chunk to a transcriber or an analyzer
  }

  final MediaFrame frame = await extract.frame(
    source,
    at: const Duration(seconds: 12),
  );
  final strip = await extract.thumbnails(source, count: 10, width: 160);
  print('${frame.width}x${frame.height}, ${strip.length} thumbnails');
}
```

The whole example is
[example/tom_media_extract_example.dart](example/tom_media_extract_example.dart).

## Documentation

- [doc/extract_guide.md](doc/extract_guide.md): the contract of the extractor, for applications and for implementations.
- [doc/api/api_summary_index.md](doc/api/api_summary_index.md): the API
  summary.

## License

BSD 3-Clause. See [LICENSE](LICENSE).
