# Signal analysis in pure Dart

`tom_media_analysis_dart` measures a sound as it streams past: its level,
its loudness after EBU R128, its true peak, and the two pictures an
application draws of it. This guide says what each figure is, how it is
measured, and how the pictures are sized.

## Feeding the analyzer

`DartSignalAnalyzer` implements `MediaSignalAnalyzer`: `add` takes one
`AudioChunk` at a time and `finish` gives the `AudioAnalysis`. The
interface's `analyze(stream)` does both for a stream, with progress and
cancellation:

```dart
final AudioAnalysis a = await DartSignalAnalyzer(expected: total).analyze(
  extractor.audio(source, format: const PcmFormat(sampleRate: 48000, channels: 2)),
  total: total,
  onProgress: (p) => print('${p.done.inSeconds} of ${total.inSeconds} s'),
  cancel: token,
);
```

The first chunk sets the format; a chunk in another format is refused with
an `ArgumentError`, and so is a sample that is not a finite number (one
NaN would make every figure NaN). `finish` is called once; nothing is added after it. A
stream with no chunk gives a result of zero length with the floor values
below.

Ask the extractor for the file's own channels at 48 kHz: the loudness is
defined at any rate, but its channel sum needs the channels, and 48 kHz is
the rate the reference meters (FFmpeg's included) work at.

## The figures

| Figure | Field | How |
| --- | --- | --- |
| Length | `duration` | frames read over the sample rate |
| Peak | `peakDbfs` | the largest sample of any channel, dBFS |
| RMS | `rmsDbfs` | the mean square of every sample of every channel, dBFS |
| True peak | `truePeakDbtp` | the largest value between the samples: each channel oversampled four times with the 48-tap polyphase filter of ITU-R BS.1770-4 Annex 2 (twice from 96 kHz, not at all from 192 kHz), the sample peak included; dBTP |
| Integrated loudness | `loudness.integrated` | BS.1770-4: 400 ms blocks every 100 ms, gated at -70 LUFS and 10 LU below their mean; LUFS |
| Largest short-term loudness | `loudness.shortTermMax` | the loudest 3 s window, one every 100 ms; LUFS |
| Loudness range | `loudness.range` | EBU Tech 3342: the 10th to the 95th percentile of the short-term values passing -70 LUFS and a gate 20 LU below their mean; LU |

Silence reads -160 (dBFS, dBTP) rather than minus infinity, so that a
result stays JSON. A loudness figure is null where it has nothing to stand
on: the integrated loudness and the range when no block passes the gates,
the short-term maximum for sound shorter than 3 s.

### Per channel, before any mix-down

Each channel is K-weighted on its own (the head's high shelf and the RLB
high pass, their coefficients computed for the sample rate from the
analogue prototype libebur128 uses), and the channels' mean squares are
summed per 100 ms with BS.1770's weights: 1 for every channel of mono and
stereo; for six channels (5.1 as L, R, C, LFE, Ls, Rs) 0 for the LFE and
1.41 for the surrounds. A mono mix averages the channels and loses what
cancels between them: speech in the left channel and music in the right
read 6 LU quieter mixed down (the analysis example's `stereo_split`).

### Memory

Samples are never kept. The loudness keeps one number per 100 ms of sound
(the weighted mean square of a sub-block), from which the blocks and the
windows are computed at `finish`: 300 kB for 24 hours.

## Pictures for display

The waveform holds a minimum and a maximum over all channels per bucket;
the spectrogram one column per stretch of time, each the level of every
band in dB. Both are sized for a screen, not for the sound:

- with `expected` (the sound's length when known), each bucket's length
  is chosen up front so that the sound fills `waveformBuckets` buckets and
  `spectrogramColumns` columns;
- without it, buckets start at one frame (one FFT frame for the
  spectrogram) and, whenever twice the number asked for is reached,
  neighbours are merged in pairs and each bucket covers twice the time.

Either way the result has between the number asked for and twice as many,
or fewer for a sound shorter than that. A number of 0 leaves the picture
out.

The spectrogram is of the channels' mean: a 2048-point FFT with a Hann
window every 512 samples, its power averaged over the bins of each of
`spectrogramBands` bands spaced evenly on a logarithmic scale from 50 Hz to
half the sample rate (a band narrower than a bin takes the bin nearest its
centre). The level is in dB where a full-scale sine filling a band reads 0;
speech and music lie mostly between -100 and -20.

## The meters on their own

`EbuR128Meter(format)` and `TruePeakMeter(format)` take interleaved
`Float32List`s through `add` and give their figures at any time: a
loudness meter on a live recording reads `integrated` while it records.

## The check

The unit tests hold the meters to EBU Tech 3341 and 3342 with generated
signals. The example of `tom_media_analysis_sherpa` reads the media
probe's fixtures and two stereo ones through each platform's own decoder
(`tom_media_extract_platform`) and holds every figure to FFmpeg's
references within 0.4 LU (integrated, short-term) and 0.5 LU (range), the
tones within 0.1 LU of -23.0 LUFS, on macOS, Windows, Linux, iOS, Android
and in the browser. The example of this package measures a WAV file from
the command line.
