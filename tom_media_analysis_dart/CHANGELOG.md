# Changelog

## 0.1.1

`DartMusicAnalyzer`: the tempo (with its half or double and a confidence)
and the key (with the second choice) of music, streamed in pure Dart, none
for sound without a beat or a key. The example prints both.

## 0.1.0

`DartSignalAnalyzer`, the streaming signal analyzer: peak and RMS, EBU R128
loudness per channel (`EbuR128Meter`: integrated, short-term, loudness
range), the true peak by four-times oversampling (`TruePeakMeter`), a
waveform and a spectrogram sized for display whatever the length.
