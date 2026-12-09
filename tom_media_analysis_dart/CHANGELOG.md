# Changelog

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
