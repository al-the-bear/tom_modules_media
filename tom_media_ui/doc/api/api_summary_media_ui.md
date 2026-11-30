# Tom Media UI API Reference: Media UI Module

## Table of Contents

- [Overview](#overview)
- [Class Hierarchy](#class-hierarchy)
- [Classes](#classes)
- [Enums](#enums)

## Overview

The media UI module provides widgets over `tom_media_model` alone: a level
meter, a record button that follows a recording through its states, and a
device picker. They take values and callbacks and know no recorder.

## Class Hierarchy

```text
StatelessWidget
├── MediaLevelMeter
├── MediaRecordButton
└── MediaDevicePicker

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
