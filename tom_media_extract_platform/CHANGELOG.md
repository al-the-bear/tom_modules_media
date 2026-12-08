# Changelog

## 0.1.2

The WebM demuxer's one unbraced `if` statement is braced
(`curly_braces_in_flow_control_structures`, which pub.dev's analysis
reports). No change in behaviour.

## 0.1.1

Android: `audio/raw` tracks (WAV, and FLAC on Android 16, whose
`MediaExtractor` decodes FLAC itself) keep the PCM encoding the extractor
states instead of being labelled float: the raw decoder passes the samples
through, so 16-bit samples were read as floats (noise and NaN). The
decoder's output is read in whatever encoding it reports (8-, 16-, 24- and
32-bit integers or float). Found by `tom_media_analysis_sherpa`'s check,
which reads FLAC fixtures.

## 0.1.0

Sound and still frames out of media files on macOS, iOS, Android, Windows,
Linux and the web, one plugin package: `PlatformMediaExtractor` implements
`tom_media_extract`'s `MediaExtractor`. Sound to a WAV file and as chunks at
the rate and channel count asked for, exact to the sample, with this
package's own resampler and channel mixer; a range of a file is placed by
the codec's lead-in and frame grid, read from the file by this package's
own MP4/QuickTime and WebM/Matroska demuxers. Frames exact or at a key
frame, thumbnails with the reader kept open, the media's facts.
Native work on a thread of its own on every platform; long media as
streams with progress and cancellation; in the browser long media are read
in pieces through WebCodecs. `FakeExtractBackend` in `testing.dart`.
