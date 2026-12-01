# Changelog

## 0.1.0

Sound and still frames out of media files on macOS, iOS, Android, Windows,
Linux and the web, one plugin package: `PlatformMediaExtractor` implements
`tom_media_extract`'s `MediaExtractor`. Sound to a WAV file and as chunks at
the rate and channel count asked for, exact to the sample, with this
package's own resampler and channel mixer; a range of a file is placed by
the codec's lead-in and frame grid, read from the file by this package's
own MP4/QuickTime and WebM/Matroska demuxers. Frames exact or at the key
frame before, thumbnails with the reader kept open, the media's facts.
Native work on a thread of its own on every platform; long media as
streams with progress and cancellation; in the browser long media are read
in pieces through WebCodecs. `FakeExtractBackend` in `testing.dart`.
