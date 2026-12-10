# tom_media_extract_platform

> **Attribution.** The Tom Framework is developed by Peter Nicolai Alexis Kyaw.
> These packages are BSD-3-Clause licensed.

Sound and still frames out of media files for the Tom media packages, over
each platform's own decoders, on macOS, iOS, Android, Windows, Linux and the
web. `PlatformMediaExtractor` implements `tom_media_extract`'s
`MediaExtractor`; one plugin package for all six platforms.

| Platform | Sound | Frames |
| --- | --- | --- |
| macOS, iOS | `AVAudioFile`, `AVAssetReader` | `AVAssetImageGenerator` |
| Android | `MediaExtractor` with `MediaCodec` | `MediaCodec`, `MediaMetadataRetriever` |
| Windows | Media Foundation's Source Reader | the Source Reader, WIC |
| Linux | the system's GStreamer | GStreamer |
| Web | WebCodecs over this package's demuxers, Web Audio | a `<video>` element |

## Features

- **Sound to a WAV file and as chunks** at the rate and channel count asked
  for, **exact to the sample**: this package's own resampler and channel
  mixer in Dart, the same on every platform, so a range of a file equals
  the same samples cut from the whole file and two neighbouring ranges fit
  without a gap or an overlap.
- **The codec's lead-in and frame grid** (AAC's priming, Opus's pre-skip,
  WebM's and Matroska's millisecond times) read from the file by this
  package's own MP4/QuickTime and WebM/Matroska demuxers and applied where
  the platform's decoder does not: the fixtures' tone lies within 0.002 ms
  of where it is on every platform.
- **Frames exact or at a key frame** (the one before, or the nearest where
  the platform seeks so), scaled, as JPEG or PNG;
  **thumbnails** with one reader kept open; the media's **facts** (duration,
  codecs, rate, channels, size, frame rate).
- **Long media** as streams with progress and cancellation; the native work
  runs on a thread of its own on every platform. In the browser long files
  are read in pieces through WebCodecs: an hour of AAC in 11.7 s in Chrome,
  an hour of Opus in 15.2 s, the script heap below 160 MB. Without
  WebCodecs, a demuxer or a decoder, files up to 10 minutes are decoded
  whole and longer ones refused as too long for this browser.
- **Unsupported files reported per platform with the platform's reason**:
  "GStreamer is missing a plug-in for this file: …", "AVFoundation finds no
  audio or video track in this file (webm)", and so on; `capabilities()`
  names what a platform needs for some files.

## Installation

Add it from pub.dev:

```yaml
dependencies:
  tom_media_extract_platform: ^0.1.2
```

Inside the Tom workspace the packages are taken by path (`path: ../tom_media_extract_platform`).

What the platforms need:

| Platform | Needs |
| --- | --- |
| macOS, iOS, Android, Windows, web | nothing |
| Linux | GStreamer 1.0 with the good plug-ins; `gstreamer1.0-libav` for AAC and H.264, `gstreamer1.0-plugins-bad` for some containers (`capabilities()` says which are missing) |

Apple's platforms read MP4, QuickTime and what AVFoundation reads; not WebM
or Matroska. The browser reads what it plays.

## Quick start

```dart
import 'package:tom_media_extract_platform/tom_media_extract_platform.dart';

Future<void> transcribeInput(String path) async {
  final extractor = PlatformMediaExtractor();
  final source = MediaSource.file(path);
  final info = await extractor.info(source);
  print('${info.duration} ${info.audioCodec}');
  await for (final chunk in extractor.audio(
    source,
    format: PcmFormat.speech, // 16 kHz mono
    onProgress: (p) => print('${((p.fraction ?? 0) * 100).round()} %'),
  )) {
    // chunk.samples: 16 kHz mono floats, chunk.start and chunk.end exact.
  }
  final frame = await extractor.frame(source, at: const Duration(seconds: 3));
  print('${frame.width}x${frame.height}');
}
```

The example application ([example/](example/)) shows a fixture's facts, its
tone and a strip of thumbnails; `flutter run --dart-define=CHECK=true` runs
the check over every fixture, and `--dart-define=HOUR=<file>` reads a long
file whole and reports the time and, in Chrome, the memory.

## Verified

The example's check over its fixtures (H.264 and AAC in MP4, HEVC and AAC
in QuickTime, VP9 and Opus in WebM, H.264 and AAC in Matroska) and two
recordings (macOS, and Android's AMR-NB) on 2026-12-01: the tone's frequency
and level, ranges exact against their neighbours, the tone's phase within
0.1 ms, both recordings on the movie's timeline (49,145 and 64,432 frames
at 16 kHz, their sound tracks' empty edits in front), frames 30, 101 and
225 exact at 1 s, 3.367 s and 7.5 s, a key
frame for 3.367 s (60 or 120 by platform; the browser has no key-frame
seek and gives 101):

| Platform | Machine | Result |
| --- | --- | --- |
| macOS 15.7 | mbp | all; WebM and Matroska refused by AVFoundation |
| iOS 18.6 | simulator on mbp | all; WebM, Matroska and AMR-NB refused |
| Android 13 | emulator on mbp | all |
| Android 14 | emulator on legiondary01 | all |
| Windows | legiondary01 | all |
| Linux | bigbeast | all with the libav and bad plug-ins; without them WebM, the others refused naming the plug-in |
| Web | Chrome 158 | all; AMR-NB refused by the browser |

## Documentation

- [doc/extract_guide.md](doc/extract_guide.md): how the sound is decoded,
  converted and placed per platform, the lead-in and codec grid, long media,
  the demuxers, frames, errors and testing.
- [doc/api/api_summary_index.md](doc/api/api_summary_index.md): the API
  summary.

## Licence check

Every package this one brings into an application, with its licence
(`flutter pub deps --no-dev`, the `LICENSE` file of each, 2026-12-01); none
is GPL, AGPL or LGPL:

| Package | Version | Licence |
| --- | --- | --- |
| `tom_media_extract`, `tom_media_model`, `tom_basics` | 0.1.0, 0.1.1, 3.4.0 | BSD-3-Clause |
| `web`, `async`, `characters`, `collection`, `crypto`, `fixnum`, `http`, `http_parser`, `meta`, `path`, `source_span`, `stack_trace`, `string_scanner`, `term_glyph`, `typed_data`, `vector_math`, `yaml_edit` | | BSD-3-Clause |
| `uuid`, `yaml` | 4.6.0, 3.1.4 | MIT |
| `material_color_utilities` | 0.13.0 | Apache-2.0 |

The demuxers are this package's own Dart code (BSD-3); no JavaScript library
is loaded in the browser. The native code uses each platform's own
frameworks: AVFoundation, Android's media framework, Media Foundation and
WIC, the browser's WebCodecs, Web Audio and media element. On Linux it
links the system's GStreamer (LGPL-2.1, installed by the system and linked
dynamically, not shipped); which plug-ins decode what, including
`gstreamer1.0-libav`, is the system's installation.

## License

BSD 3-Clause. See [LICENSE](LICENSE).
