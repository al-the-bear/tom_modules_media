# Changelog

## 0.1.3

`DartMusicAnalyzer` gives the key a confidence
(`MusicKeyEstimate.confidence`, `tom_media_model` 0.2.2): one minus the
best score of a key unrelated to it (not its fifths, relative or parallel
key) over its own. On 354 real items, kit mixes, songs and single loops,
first answers at 0.45 or more were right 26 times in 36, those below 42
times in 99. The answers themselves are unchanged. Tried and left out,
since they lowered the first answer: harmonic-sum pitch salience before
the chroma, with and without its harmonics explained away, and keys voted
from 4 s or 8 s windows. `tool/measure_music.dart` reports how the
confidence splits right from wrong answers.

## 0.1.2

`DartMusicAnalyzer`: the tempo keeps only lags that divide the bar into
whole beats, so a dotted-eighth pulse is no longer read as 4/3 of the
tempo; the key is matched with the EDMA profiles, which read modal minor
loops as minor. On 354 real items the first tempo is right 62 % (was
61 %), the first or its half or double 89 % (was 83 %); the key on kit
mixes 12 of 18 (was 10). `tool/measure_music.dart` measures it on a set
of real music named by a manifest.

## 0.1.1

`DartMusicAnalyzer`: the tempo (with its half or double and a confidence)
and the key (with the second choice) of music, streamed in pure Dart, none
for sound without a beat or a key. The example prints both.

## 0.1.0

`DartSignalAnalyzer`, the streaming signal analyzer: peak and RMS, EBU R128
loudness per channel (`EbuR128Meter`: integrated, short-term, loudness
range), the true peak by four-times oversampling (`TruePeakMeter`), a
waveform and a spectrogram sized for display whatever the length.
