# Changelog

## 0.2.2

`MusicKeyEstimate.confidence`: how far the key stands above every key
unrelated to it (its fifths, relative and parallel key are left out), 0 to
1, or null where the analyzer gives none; in the JSON as `confidence` when
set, and JSON without it still reads.

## 0.2.1

The results of a music analysis: `MusicAnalysis` (duration, `tempo`,
`key`), `MusicTempo` (`bpm`, the half or double as `alternative`, a
`confidence`), `MusicKeyEstimate` (the key and the second choice) and
`MusicKey` with `MusicMode` (named and parsed as `C`, `A#m`, flats read as
sharps; `relative`), each with JSON.

## 0.2.0

How far a result is right: `wordErrorRate` (with `comparableWords`),
`spanAgreement` (`SpanAgreement`: precision, recall, F1 over 10 ms frames)
and `diarizationError` (`DiarizationError`: rate, speakers found, mapping),
the measures the examples' checks hold the engines to.

## 0.1.1

`readMediaHeader` reads a media file's header (WAV, MP4 and M4A, FLAC, Ogg
Opus; WebM named) through a `MediaByteReader`: `MemoryMediaByteReader`, and
`FileMediaByteReader` behind the new entry point `io.dart`.

## 0.1.0

The values the Tom media packages exchange: media sources, audio formats and
sample chunks, frames, media facts, recording settings and results,
transcripts with their text, SRT and WebVTT exports and their join with
speaker turns, analysis results, capabilities, progress and typed errors, each
with JSON.
