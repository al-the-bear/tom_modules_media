# Changelog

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
