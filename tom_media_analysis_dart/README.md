# tom_media_analysis_dart

> **Attribution.** The Tom Framework is developed by Peter Nicolai Alexis Kyaw.
> These packages are BSD-3-Clause licensed.

The signal figures of a sound in pure Dart: peak and RMS, EBU R128
loudness, the true peak, a waveform and a spectrogram for display. An
implementation of `tom_media_analysis`'s `MediaSignalAnalyzer`. No Flutter
and no platform code: the same analyzer runs in an application on every
platform, in a command-line tool and on a server.

## Features

- **Streamed.** The sound is fed chunk by chunk as an extractor or a
  recorder gives it; the analyzer never holds it. An hour costs what a
  minute costs, apart from one number per 100 ms for the loudness.
- **EBU R128 measured per channel.** Integrated loudness, the largest
  short-term loudness and the loudness range after ITU-R BS.1770-4 and
  EBU Tech 3341/3342: each channel K-weighted on its own and the channels
  summed with their weights before any mix-down (5.1: the LFE left out, the
  surrounds at 1.41). Any sample rate, measured as it is.
- **True peak** by four-times oversampling with BS.1770's interpolation
  filter.
- **Sized for display whatever the length.** A waveform (minimum and
  maximum per bucket) and a spectrogram (logarithmic bands from 50 Hz to
  half the sample rate) with between the number of buckets asked for and
  twice as many: sized up front when the length is known, merged in pairs
  as the sound grows when it is not.
- **The meters on their own.** `EbuR128Meter` and `TruePeakMeter` measure
  without the rest.

## Installation

Add it from pub.dev:

```yaml
dependencies:
  tom_media_analysis_dart: ^0.1.0
```

Inside the Tom workspace the packages are taken by path (`path: ../tom_media_analysis_dart`).

## Quick start

```dart
import 'package:tom_media_analysis_dart/tom_media_analysis_dart.dart';

Future<void> report(Stream<AudioChunk> sound, Duration length) async {
  final AudioAnalysis a = await DartSignalAnalyzer(expected: length).analyze(
    sound,
    onProgress: (p) => print('${p.done.inSeconds} s'),
  );
  print('${a.loudness.integrated} LUFS, '
      'range ${a.loudness.range} LU, true peak ${a.truePeakDbtp} dBTP');
}
```

`sound` is any `AudioChunk` stream: `tom_media_extract_platform` gives one
from a recording or video at the rate and channels asked for (48 kHz in the
file's own channels is what a loudness meter wants), a recorder gives one
live. `a.waveform` and `a.spectrogram` are what `tom_media_ui`'s
`MediaWaveformView` and `MediaSpectrogramView` draw. A WAV file from the
command line is [example/tom_media_analysis_dart_example.dart](example/tom_media_analysis_dart_example.dart):

```sh
dart run example/tom_media_analysis_dart_example.dart sound.wav
```

## Accuracy

Held by the tests to EBU Tech 3341 (cases 1 to 4, the stereo tone at -23
and -33 dBFS within 0.1 LU, at 48, 44.1 and 16 kHz) and Tech 3342 (the
loudness range of -20/-30 and -40/-20 LUFS within 0.1 LU); the true peak to
Tech 3341's tolerance (+0.2/-0.4 dB). Against FFmpeg's `ebur128` filter on
the media probe's eleven mono fixtures and the analysis example's two
stereo fixtures: integrated within 0.13 LU, short-term within 0.15 LU, the
range within 0.44 LU; the tones -23.0 LUFS. The analysis example holds
those bounds (0.4, 0.4, 0.5 LU) on every platform, over each platform's
own decoder. About a hundred times real time on a desktop, true peak and
spectrogram included.

## Documentation

- [doc/analysis_dart_guide.md](doc/analysis_dart_guide.md): what each
  figure is, how it is measured, sizing for display, and the check.
- [doc/api/api_summary_index.md](doc/api/api_summary_index.md): the API
  summary.

## Licence check

Every package this one brings into an application, with its licence
(`dart pub deps --no-dev`, the `LICENSE` file of each, 2026-12-07); none is
GPL, AGPL or LGPL:

| Package | Version | Licence |
| --- | --- | --- |
| `tom_media_analysis`, `tom_media_model`, `tom_basics` | 0.1.0, 0.1.1, 3.5.0 | BSD-3-Clause |
| `fftea` | 1.5.0+1 | Apache-2.0 |
| `async`, `collection`, `crypto`, `fixnum`, `http`, `http_parser`, `meta`, `path`, `source_span`, `stack_trace`, `string_scanner`, `term_glyph`, `typed_data`, `web`, `yaml_edit` | | BSD-3-Clause |
| `uuid`, `yaml` | 4.6.0, 3.1.4 | MIT |

The package uses no model.

## License

BSD 3-Clause. See [LICENSE](LICENSE).
