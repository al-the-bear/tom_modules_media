# Signal analysis in pure Dart

`tom_media_analysis_dart` measures a sound as it streams past: its level,
its loudness after EBU R128, its true peak, and the two pictures an
application draws of it; and, for music, its tempo and key. This guide
says what each figure is, how it is measured, and how the pictures are
sized.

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

## Tempo and key

`DartMusicAnalyzer` implements `MediaMusicAnalyzer` and is fed the same
way; `finish` gives a `MusicAnalysis` with the `duration`, a `tempo` and a
`key`, either null where there is none. The sound is mixed to mono, at any
sample rate.

```dart
final MusicAnalysis m = await DartMusicAnalyzer().analyze(sound);
// m.tempo: bpm 128.2, alternative 64.1, confidence 0.88
// m.key:   key C (major), alternative C minor, confidence 0.52
```

Both come as two candidates, because neither can be decided by the sound
alone often enough to show only one.

### Tempo

The onset strength is the rise of the log power in 24 bands from 30 Hz to
8 kHz, about 86 values a second. It is autocorrelated in 12-second windows
(half overlapping, each detrended by a 0.5 s moving average and normalised
to its lag 0); the beat's period is the lag between 40 and 240 BPM whose
multiples repeat most, weighted by a preference for tempos near
`preferredBpm` (110 by default, an octave wide on a log scale). A bar
holds a whole number of beats: the strongest repetition between 1.2 and
6 s is taken as the bar, and a lag that does not divide it into 2, 3, 4,
6, 8, 12 or 16 beats (within a frame per beat) keeps 30 % of its score.
That removes the dotted-eighth reading (4/3 of the tempo) that the 3+3+2
patterns of hip-hop and reggae suggest.

- `bpm` is that tempo, `alternative` its half or double — whichever
  repeats more within 40 to 240 BPM. The octave is not in the onset
  pattern: on real loops a third of the misses are the half or double, and
  only the preference moves them (a library of slow loops is better served
  by `preferredBpm: 100`).
- `confidence` is the autocorrelation at the beat, 0 to 1: above 0.8 a
  steady, quantised beat; around 0.3 a loose or swung one.
- No tempo for less than six seconds of sound, nearly no onsets, or a
  pattern that hardly repeats (the peak less than 0.08 above the mean of
  the lags): speech, noise, a held tone, silence. A voice or an effect
  repeated as a loop has a pulse and keeps one.

### Key

The sound is decimated to about 11 kHz and read with a long FFT (about
0.6 s); spectral peaks between 45 Hz and 2.1 kHz that stand above twice
their local floor are put into a chroma at a tenth of a semitone, the bass
(below 200 Hz) apart from the rest. The tuning offset is found and folded
in; the twelve pitch classes are correlated with the EDMA major and minor
profiles (Faraldo, Jordà and Herrera, 2017), and the tonic gets a bonus
from the bass. Their minor profile weights the flat seventh above the
leading tone, as modal minor loops use it; profiles from classical
corpora read such a loop as the major key a whole step below.

- `key` is the best key, `alternative` the second. The misses on real
  music are near keys: a fifth, the chord a whole step below the tonic
  (modal ♭VII, D minor read as C), or the other mode; a relative key is
  undecidable where the music itself is (Am–F–C–G is C major's
  vi–IV–I–V).
- `confidence` is one minus the best score of a key unrelated to `key`
  over the score of `key`, 0 to 1. Unrelated means not its fifths, its
  relative or its parallel key: those are the usual second choices, and
  telling them apart is what `alternative` is for. So a high value says
  the key lies in that neighbourhood. On the real music below, first
  answers with a confidence of 0.45 or more were right 26 times in 36
  (72 %), those below 42 times in 99 (42 %); the bottom quarter, below
  about 0.18, was right a third of the time. Clear generated pieces lie
  between 0.29 and 0.58; a held whole-tone, diminished or chromatic
  cluster, where no key stands out, below 0.1. The margin between the two
  candidates says less: right answers have hardly more of it than wrong
  ones.
- No key when the chroma is not concentrated on semitones, the tonal
  peaks hold less than 12 % of the spectrum, or fewer than two pitch
  classes sound: speech, noise, a single tone, drums alone.

### How good it is

Measured on 354 real loops, songs and kit mixes, royalty-free material
measured where it lies and never kept as a fixture: the first tempo right
(±4 %) 62 % of the time, the first or its half or double 89 %; the key
right on 12 of 18 kit mixes and 52 of 137 single loops (25 get none), the
first or second choice on 14 of 18 and 66 of 137; the key's confidence
as above. The unit tests use
generated pieces (drums, bass, a chord a bar, a melody, ending on the
tonic) at five tempos and in six keys, and hold the key exact (its
confidence at least 0.25) and the tempo to one of the two candidates —
the first between 90 and 128 BPM; held chords hold the confidence high
for the C major scale over a C bass and low for symmetric clusters.

`tool/measure_music.dart` measures it on such a set where the music lies:
a manifest (default `~/Music/tom_tempo_key/manifest.tsv`) names per line
the category, the tempo and key labels, whether the item is a loop
(repeated to 30 s) and its files (mixed when several); `ffmpeg` decodes
them. It prints the tallies per category, the misses by kind (the half or
double, 4/3, a fifth, the relative, the flat seventh), how the key's
confidence splits right from wrong answers, and with `--out` one line per
item. `measureMusic` takes any `MediaMusicAnalyzer`, for
trying a variant against the same set.

## The check

The unit tests hold the meters to EBU Tech 3341 and 3342 with generated
signals. The example of `tom_media_analysis_sherpa` reads the media
probe's fixtures and two stereo ones through each platform's own decoder
(`tom_media_extract_platform`) and holds every figure to FFmpeg's
references within 0.4 LU (integrated, short-term) and 0.5 LU (range), the
tones within 0.1 LU of -23.0 LUFS, on macOS, Windows, Linux, iOS, Android
and in the browser. The example of this package measures a WAV file from
the command line, tempo and key included.
