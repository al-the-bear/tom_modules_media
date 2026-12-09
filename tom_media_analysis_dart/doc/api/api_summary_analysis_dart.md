# Tom Media Analysis Dart API Reference: Analysis Dart Module

## Table of Contents

- [Overview](#overview)
- [Class Hierarchy](#class-hierarchy)
- [Classes](#classes)

## Overview

The signal figures of a sound in pure Dart, streamed: `DartSignalAnalyzer`
implements `MediaSignalAnalyzer`; `EbuR128Meter` and `TruePeakMeter` are
the meters it is built from, usable on their own. `DartMusicAnalyzer`
implements `MediaMusicAnalyzer`: the tempo and key of music.

## Class Hierarchy

```text
MediaSignalAnalyzer (interface, tom_media_analysis)  ← DartSignalAnalyzer
MediaMusicAnalyzer (interface, tom_media_analysis)   ← DartMusicAnalyzer
EbuR128Meter
TruePeakMeter
```

## Classes

### DartSignalAnalyzer

| Member | Description |
| --- | --- |
| `DartSignalAnalyzer({expected, waveformBuckets = 1000, spectrogramColumns = 600, spectrogramBands = 64, truePeak = true})` | An analyzer; `expected` is the sound's length when known, to size the pictures; 0 buckets or columns leaves a picture out; `truePeak: false` leaves the true peak null. |
| `expected`, `waveformBuckets`, `spectrogramColumns`, `spectrogramBands`, `truePeak` | The settings. |
| `lowestHz` | `static const double` 50: the spectrogram's lowest band edge. |
| `capabilities({cancel})` | Always available. |
| `add(chunk)` | Takes one chunk; the first sets the format, a chunk in another or a sample that is not a finite number is an `ArgumentError`; `StateError` after `finish`. |
| `finish()` | The `AudioAnalysis`: duration, peak, RMS, true peak, loudness, waveform, spectrogram. Once only. |
| `analyze(sound, {total, onProgress, cancel})` | From `tom_media_analysis`: `add` for every chunk of a stream, then `finish`. |
| `dispose()` | Nothing to free. |

### DartMusicAnalyzer

| Member | Description |
| --- | --- |
| `DartMusicAnalyzer({preferredBpm = 110})` | An analyzer; of a tempo and its half or double, the one nearer `preferredBpm` wins where the beat alone does not decide (40 to 240). |
| `preferredBpm` | The setting. |
| `capabilities({cancel})` | Always available. |
| `add(chunk)` | Takes one chunk, mixed to mono; the first sets the format, a chunk in another or a sample that is not a finite number is an `ArgumentError`; `StateError` after `finish`. |
| `finish()` | The `MusicAnalysis`: the tempo with its half or double and a confidence, the key with its second choice and a confidence (how far it stands above every key unrelated to it); no tempo for less than 6 s or no repeating beat, no key for sound that is not tonal. Once only. |
| `analyze(sound, {total, onProgress, cancel})` | From `tom_media_analysis`: `add` for every chunk of a stream, then `finish`. |
| `dispose()` | Nothing to free. |

### EbuR128Meter

| Member | Description |
| --- | --- |
| `EbuR128Meter(format)` | A meter for interleaved samples in `format`, each channel K-weighted on its own. |
| `format` | The `PcmFormat`. |
| `add(samples)` | Takes interleaved samples, a whole number of frames (else `ArgumentError`). |
| `integrated` | `double?`, LUFS: gated at -70 LUFS and -10 LU; null when nothing passes. |
| `shortTermMax` | `double?`, LUFS: the loudest 3 s window; null under 3 s. |
| `range` | `double?`, LU: EBU Tech 3342; null when no short-term value passes. |
| `loudness` | The three as a `Loudness`. |
| `weightsFor(channels)` | `static List<double>`: BS.1770's channel weights (5.1: `[1, 1, 1, 0, 1.41, 1.41]`). |
| `lufsOf(meanSquare)` | `static double`: -0.691 + 10 log10 of a mean square; `floorDb` for silence. |
| `floorDb` | `static const double` -160: what silence reads. |

### TruePeakMeter

| Member | Description |
| --- | --- |
| `TruePeakMeter(format)` | A meter oversampling each channel four times (twice from 96 kHz, not from 192 kHz) with BS.1770-4 Annex 2's filter. |
| `format` | The `PcmFormat`. |
| `add(samples)` | Takes interleaved samples. |
| `peak` | `double`: the true peak as an amplitude, never below the sample peak. |
| `dbtp` | `double`: the true peak in dBTP; -160 for silence. |
