# Tom Media UI API Reference: Media UI Module

## Table of Contents

- [Overview](#overview)
- [Class Hierarchy](#class-hierarchy)
- [Classes](#classes)
- [Enums](#enums)

## Overview

The media UI module provides widgets over `tom_media_model` alone: a level
meter, a record button that follows a recording through its states, a
device picker, a transcript view, a waveform with speech and speaker
marks and a spectrogram. They take values and callbacks and
know no recorder and no engine.

## Class Hierarchy

```text
StatelessWidget
├── MediaLevelMeter
├── MediaRecordButton
├── MediaDevicePicker
├── MediaTranscriptView
├── MediaWaveformView
└── MediaSpectrogramView

MediaRecordButtonLabels
```

## Classes

### MediaLevelMeter

A bar of how loud the sound is.

| Constructor | Description |
| --- | --- |
| `MediaLevelMeter` | `level` required; `range` (60), `warnDbfs` (−12), `clipDbfs` (−3), `thickness` (12), `axis`, `semanticsLabel`. |

| Property | Type | Description |
| --- | --- | --- |
| `level` | `AudioLevel?` | The level; null shows an empty meter. |
| `range` | `double` | The decibels the meter spans. |
| `warnDbfs` | `double` | From this level the bar is amber. |
| `clipDbfs` | `double` | From this level the bar is red. |
| `thickness` | `double` | The bar's height or width. |
| `axis` | `Axis` | Horizontal or upright. |
| `semanticsLabel` | `String` | What a screen reader says. |

| Method | Returns | Description |
| --- | --- | --- |
| `colorFor` | `Color` | The colour for a level. |

### MediaRecordButton

A record button through the states of a recording.

| Constructor | Description |
| --- | --- |
| `MediaRecordButton` | `state` required; `onRecord`, `onStop`, `onPause`, `onResume`, `elapsed`, `unavailableReason`, `labels`. |

| Property | Type | Description |
| --- | --- | --- |
| `state` | `MediaRecordButtonState` | Where the recording stands. |
| `onRecord` | `VoidCallback?` | Record pressed. |
| `onStop` | `VoidCallback?` | Stop pressed. |
| `onPause` | `VoidCallback?` | Given, a pause button stands beside stop. |
| `onResume` | `VoidCallback?` | Resume pressed. |
| `elapsed` | `Duration?` | The time recorded, shown while recording. |
| `unavailableReason` | `String?` | Why nothing can be recorded. |
| `labels` | `MediaRecordButtonLabels` | The words. |

| Method | Returns | Description |
| --- | --- | --- |
| `formatElapsed` | `String` | Static: a time as `m:ss`, or `h:mm:ss` from an hour. |

### MediaRecordButtonLabels

The words the record button shows.

| Constructor | Description |
| --- | --- |
| `MediaRecordButtonLabels` | `record`, `stop`, `pause`, `resume`, `starting`, `stopping`, English by default. |

### MediaDevicePicker

A drop-down of devices with the system's default first.

| Constructor | Description |
| --- | --- |
| `MediaDevicePicker` | `devices`, `selected`, `onChanged` required; `enabled`, `defaultLabel`, `emptyLabel`, `label`. |

| Property | Type | Description |
| --- | --- | --- |
| `devices` | `List<MediaDevice>` | The devices. |
| `selected` | `MediaDevice?` | The device chosen; null for the default. |
| `onChanged` | `ValueChanged<MediaDevice?>` | Told the choice. |
| `enabled` | `bool` | False while recording. |
| `defaultLabel` | `String` | The entry for the system's default. |
| `emptyLabel` | `String` | Shown without devices. |
| `label` | `String?` | Above the field. |

### MediaTranscriptView

A transcript as a list, one row per segment.

| Constructor | Description |
| --- | --- |
| `MediaTranscriptView` | `transcript` required; `onSeek`, `position`, `speakerName`, `emptyText`, `padding`, `shrinkWrap`. |

| Property | Type | Description |
| --- | --- | --- |
| `transcript` | `MediaTranscript` | The transcript shown. |
| `onSeek` | `ValueChanged<Duration>?` | Told a segment's start when its row is tapped, a word's start when the word is (with word times). |
| `position` | `Duration?` | Marks the segment it falls in. |
| `speakerName` | `String Function(String)?` | How a speaker's label is shown. |
| `emptyText` | `String` | Shown without segments. |

| Static | Returns | Description |
| --- | --- | --- |
| `speakerColor(speaker, scheme)` | `Color` | The colour of a speaker's label, the same for a label everywhere. |
| `clock(time)` | `String` | `m:ss`, or `h:mm:ss` past an hour. |

### MediaWaveformView

A waveform with speech and speaker marks under it.

| Constructor | Description |
| --- | --- |
| `MediaWaveformView` | `waveform` required; `speech`, `speakers`, `position`, `onSeek`, `color`, `speechColor`, `height` (96), `markHeight` (6), `semanticLabel`. |

| Property | Type | Description |
| --- | --- | --- |
| `waveform` | `Waveform` | The minimum and maximum per bucket, any number of buckets. |
| `speech` | `List<TimeSpan>` | Drawn as a band under the wave. |
| `speakers` | `List<SpeakerTurn>` | Drawn as a band coloured per speaker (`MediaTranscriptView.speakerColor`). |
| `position` | `Duration?` | Drawn as a line. |
| `onSeek` | `ValueChanged<Duration>?` | Told the time tapped or dragged to. |
| `color`, `speechColor` | `Color?` | The wave's and the speech band's colours; the theme's primary and tertiary by default. |
| `height`, `markHeight` | `double` | The height taken where the parent leaves it open; each band's. |

| Method | Returns | Description |
| --- | --- | --- |
| `timeAt(dx, width)` | `Duration` | The time at `dx` of a view `width` wide, clamped to the sound. |

### MediaSpectrogramView

A spectrogram, time across and frequency up.

| Constructor | Description |
| --- | --- |
| `MediaSpectrogramView` | `spectrogram` required; `minDb` (-100), `maxDb` (-20), `position`, `onSeek`, `height` (128), `semanticLabel`. |

| Static | Returns | Description |
| --- | --- | --- |
| `colorFor(level, minDb, maxDb)` | `Color` | A level's colour, dark to bright, clamped to the range. |

## Enums

### MediaRecordButtonState

| Value | Description |
| --- | --- |
| `idle` | Records when pressed. |
| `starting` | Waits while the recorder starts. |
| `recording` | Stops when pressed. |
| `paused` | Stops, or resumes. |
| `stopping` | Waits while the recording is saved. |
| `unavailable` | Off, with the reason. |
