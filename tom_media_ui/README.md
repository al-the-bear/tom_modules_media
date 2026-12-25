# tom_media_ui

> **Attribution.** The Tom Framework is developed by Peter Nicolai Alexis Kyaw.
> These packages are BSD-3-Clause licensed.

Widgets of the Tom media packages, over `tom_media_model` alone: they take
the model's values and callbacks and know no recorder, so an application
wires them to whichever implementation it chose and gets no platform code
from them.

## Features

- **`MediaLevelMeter`** — how loud the sound is: an `AudioLevel` on a scale
  of 60 dB (or another `range`), green, amber from −12 dBFS, red from
  −3 dBFS where the sound is about to distort; empty without a level;
  horizontal or upright; read out by a screen reader.
- **`MediaRecordButton`** — a record button through its states
  (`MediaRecordButtonState`): record, wait while starting, stop with pause
  and resume beside it where the recorder can pause, wait while saving, and
  off with the reason when nothing can be recorded; the time recorded beside
  it.
- **`MediaDevicePicker`** — a drop-down of microphones or cameras with the
  system's default first; off while recording; a device that went away is
  shown as the default.
- **`MediaTranscriptView`** — a transcript, one row per segment: its time,
  its speaker (coloured, the same colour for a speaker everywhere) where a
  speaker analysis named one, and its text. A tap on a row reports the
  segment's start, a tap on a word the word's, where the transcript has
  word times; `position` marks the segment being played.
- **`MediaWaveformView`** — a waveform (minimum and maximum per bucket,
  any number of buckets drawn across the width), with the speech stretches
  and the speakers' turns marked under it in their colours; a tap or a
  drag reports the time.
- **`MediaSpectrogramView`** — a spectrogram, time across and frequency
  up, each level on a dark-to-bright scale between `minDb` and `maxDb`; a
  tap reports the time.
- **Every text is a parameter** with an English default
  (`MediaRecordButtonLabels`, `defaultLabel`, `semanticsLabel`,
  `emptyText`, ...).

## Installation

Add it from pub.dev:

```yaml
dependencies:
  tom_media_ui: ^0.4.0
```

Inside the Tom workspace the packages are taken by path (`path: ../tom_media_ui`).

## Quick start

```dart
import 'package:material_ui/material_ui.dart';
import 'package:tom_media_ui/tom_media_ui.dart';

Widget recorderPanel({
  required List<MediaDevice> microphones,
  required MediaDevice? microphone,
  required ValueChanged<MediaDevice?> onMicrophone,
  required AudioLevel? level,
  required MediaRecordButtonState state,
  required Duration elapsed,
  required VoidCallback onRecord,
  required VoidCallback onStop,
}) => Column(
  children: [
    MediaDevicePicker(
      label: 'Microphone',
      devices: microphones,
      selected: microphone,
      enabled: state == MediaRecordButtonState.idle,
      onChanged: onMicrophone,
    ),
    MediaLevelMeter(level: level),
    MediaRecordButton(
      state: state,
      elapsed: elapsed,
      onRecord: onRecord,
      onStop: onStop,
    ),
  ],
);
```

The example ([example/](example/)) shows the three widgets fed by a
simulated recording; the recording packages' examples use them with a real
microphone and camera.

## Documentation

- [doc/media_ui_guide.md](doc/media_ui_guide.md): the widgets, their states
  and how they are wired to a recorder.
- [doc/api/api_summary_index.md](doc/api/api_summary_index.md): the API
  summary.

## Licence check

Every package this one brings into an application, with its licence
(`flutter pub deps --no-dev`, the `LICENSE` file of each, 2026-11-30); none
is GPL, AGPL or LGPL:

| Package | Version | Licence |
| --- | --- | --- |
| `tom_media_model`, `tom_basics` | 0.1.1, 3.4.0 | BSD-3-Clause |
| `material_ui`, `web`, `async`, `characters`, `collection`, `crypto`, `fixnum`, `http`, `http_parser`, `meta`, `path`, `source_span`, `stack_trace`, `string_scanner`, `term_glyph`, `typed_data`, `vector_math`, `yaml_edit` | | BSD-3-Clause |
| `uuid`, `yaml` | 4.6.0, 3.1.4 | MIT |
| `material_color_utilities` | 0.13.0 | Apache-2.0 |

No native code.

## License

BSD 3-Clause. See [LICENSE](LICENSE).
