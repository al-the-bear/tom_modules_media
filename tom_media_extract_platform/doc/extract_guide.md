# How the extraction works

`PlatformMediaExtractor` is the same Dart code on every platform. Below it
an `ExtractBackend` decodes: the native code behind the method channel
`tom_media_extract_platform` (`ChannelExtractBackend`) on macOS, iOS,
Android, Windows and Linux, and the browser's own code
(`WebExtractBackend`, registered by Flutter's plugin registration). A test
puts `FakeExtractBackend` (`testing.dart`) in its place.

## Sound

### What the platforms decode

| Platform | Decoder | Rate given to Dart |
| --- | --- | --- |
| macOS, iOS | `AVAudioFile` where it opens the file, else `AVAssetReader` | the track's |
| Android | `MediaExtractor` with `MediaCodec` (float PCM asked for where a decoder decodes, the extractor's own encoding kept for `audio/raw`: WAV, and FLAC on Android 16, whose `MediaExtractor` decodes it itself) | the track's (twice it for HE-AAC) |
| Windows | Media Foundation's Source Reader, float PCM | the track's |
| Linux | the system's GStreamer (`uridecodebin`, `audioconvert`, `appsink`), F32LE | the track's |
| Web | WebCodecs' `AudioDecoder` over this package's demuxers; else Web Audio's `decodeAudioData` | the track's; the rate asked for with `decodeAudioData` |

Each decoded block comes to Dart with its **position**: the index of its
first frame at the decoder's rate, counted from the start of the media.

### The conversion (Dart, the same everywhere)

`PcmConverter` mixes the channels (to mono the average, mono to more a
copy, otherwise channel `c` takes source channel `c % sourceChannels`) and
resamples with a windowed sinc (Blackman window, eight zero crossings each
side, cut-off at 0.95 of the lower Nyquist rate, weights computed once per
output phase). Every output frame is computed at its exact time from the
input around it, so the output does not depend on how the decoder cut its
blocks: two neighbouring ranges of one file fit together without a gap or
an overlap, and a range equals the same samples cut from the whole file.

Blocks are placed by their positions: a gap becomes silence, an overlap is
dropped, a block within a millisecond (and one frame) of where the one
before ended follows on, since WebM and Matroska keep times in whole
milliseconds.

A range is read from 200 ms before its start (`PlatformMediaExtractor.preroll`):
the decoder's first block after a seek may start late or be a part of a
packet, and the resampler needs input before the first output frame.
`_Chunker` cuts the output into chunks of whole microseconds, so each chunk
starts where the one before ended.

### Lead-in and codec grid

A compressed track's first packet decodes to samples before the media
starts: AAC's priming (1024 samples), Opus's pre-skip (312 samples at
48 kHz in the fixtures). The container says how many: an MP4's or
QuickTime file's edit list, a Matroska track's `CodecDelay`. Not every
platform's decoder takes them off, and WebM and Matroska stamp each packet
in whole milliseconds, which AAC's and Opus's frames are not.

So on the platforms with files the native backend reads the file itself with
this package's demuxers (`ChannelExtractBackend.fileReader`, registered by
`TomMediaExtractPlatformIo` on the five native platforms):

- **The movie's timeline.** An MP4's or QuickTime file's edit list says
  where the sound starts in the movie: empty edits before it
  (`AudioDemuxer.delay`), then the media from its media time (the codec's
  priming dropped); `AudioDemuxer.leadIn` is the media time less the empty
  edits. The native side says what its positions include (`edits`):
  `applied`, the movie's timeline; `ignored`, the container's own times
  (the lead-in is taken off); `mediaStartIfSeveral`, Media Foundation's
  rule below. WebM and Matroska have no edit list; their `CodecDelay` is
  the lead-in.
- **Blocks stamped alike.** A block stamped as the one before follows on
  from it: Media Foundation stamps every frame of one AMR sample (three or
  four 20 ms frames) with the sample's time. When the first blocks are
  stamped alike and the block stamped otherwise after them starts inside
  them, they were times before the start clamped to 0 (Media Foundation
  again): they are put back to back before it.
- **The codec grid**: AAC's packets are 1024 samples, an Opus packet's
  length is read from its first byte. The first block is put on the grid
  (packets start at multiples of the packet length minus the lead-in) when
  it lies within a millisecond of it; a long first block whose start is off
  the grid but whose end is on it began with the end of a packet.
- **A first block shorter than a packet** is held until the next block
  shows which part of a packet it is: when the next block follows on, it is
  the packet's end and ends where the next one starts (GStreamer cuts the
  part before the seek); when a gap follows, it is the packet's start and
  stays at its own place, the gap becoming silence (Media Foundation's Opus
  decoder, below).

Apple's decoders seek to any frame and stamp every buffer exactly
(`positionsExact: true`): no grid is used there.

What each platform does, as measured on the fixtures and the two
recordings:

| Platform | MP4 / QuickTime (edit list) | AAC in Matroska | Opus in WebM |
| --- | --- | --- | --- |
| macOS, iOS | the movie's timeline, exact positions (`AVAudioFile` applies an MP4's edit list, not a QuickTime file's: the package does; it leaves out an empty edit before the sound: the package puts it back) | not readable | not readable |
| Android | the movie's timeline where `MediaExtractor` states the encoder delay (`applied`) | the container's times (`ignored`) | the container's times, without `CodecDelay` (`ignored`); the first packet after a start or a seek comes out 648 of its 960 samples long, stamped with the packet's time |
| Windows | the media start applied when the sound's edit list has more than one entry (an empty edit first, even one of length 0), never the empty edit, times before the start clamped to 0; with one entry the container's own times (`mediaStartIfSeveral`); each frame of an AMR sample stamped with the sample's time | the container's times | the container's times, without `CodecDelay`; the first packet after a start or a seek comes out 648 of its 960 samples long, stamped with the packet's time |
| Linux | the container's own times, neither the media start nor the empty edit (`ignored`) | the container's times (`ignored`) | pre-skip off (`applied`); the first buffer after a seek is the packet's end, stamped with the seek's time |
| Web | this package's demuxer: the movie's timeline | the same | the decoder is told there is no pre-skip (Chrome cuts it from the first packet of every decoder, also after a seek) |

Media Foundation's rule was found by measuring its stamps for files that
differ in one property each. Neither the media time's value, the movie's
time scale, the brands, the writer, the box order, the sample description
(the AudioSpecificConfig, `btrt`, the ES_ID), the roll group, the chunk
layout, the first packet, the edit's length nor the video track decide it;
the number of entries does: ffmpeg's fixture (one entry) given an empty
edit before its media is placed by the media time, and Apple's recording
cut to its one media entry is not.

The example's check measures it: the fixtures' tone is a sine with phase 0
at time 0, and a range from 1.5 s must lie within 0.1 ms of it. On every
platform that reads them the fixtures measure 0.0002 ms (AAC; 0.0011 ms for
the Matroska one in the browser) and 0.002 ms (Opus).

A recording made on Apple's platforms starts its sound track with an empty
edit (76 ms in the macOS fixture) and drops 2112 priming samples; Android's
emulator recording has an empty edit of 47 ms and AMR-NB sound. On every
platform that reads them their sound comes out on the movie's timeline:
the macOS recording 3.0716 s with the sound from 76 ms (49,145 frames at
16 kHz), the Android one 4.027 s with the sound from 47 ms (64,432 frames;
its AMR decodes to 3.98 s, 20 ms short of what its sample table states, on
every decoder).

One limit is the platforms': what Media Foundation's and Android's Opus
decoders give for the first packet after a start or a seek is 648 samples
and not where its stamp says. After a seek it lies in the 200 ms read before
the range; at the very start of a file the first 13.5 ms are not exact (the
tone measured 0.7 ms early there on Windows, the sound after it exact).

### The end

A decoder's last block runs past the media's end by the codec's padding.
Where the container states the end exactly (`AudioDemuxer.mediaEnd`), the
backend says so (`AudioOpened.end`) and the extractor stops there, on the
platforms with files and in the browser, on the same grid-placed timeline as
the sound:
an MP4's or QuickTime file's edit for the sound track (or the track's own
duration), which may end before the movie (a recording's sound track can be
shorter than its video); a WebM's or Matroska file's padding marked on its
last block (`DiscardPadding`, found from the last cue; the block's
millisecond time put on Opus's packet grid). Media Foundation
keeps WebM's padding (13.5 ms in the fixture); GStreamer cuts it itself. A
Matroska file that marks no padding (the fixture's AAC one) keeps it on
every platform: the file does not say where its sound ends.

## Long media

Sound is a stream of chunks (`audio`), written to a WAV file chunk by chunk
(`audioToWav`): nothing holds the whole file. Progress is reported per
chunk, cancellation is checked before every read and closes the reader.

The native code runs on a thread of its own on every platform: a serial
dispatch queue on Apple's platforms, an executor on Android, a worker thread
with its own COM apartment on Windows (answers posted to the window's
message loop), a one-thread pool on Linux (answers on the main context).

In the browser a long file is read in pieces: the demuxer reads the packets
out of the file's Blob slice by slice and WebCodecs' `AudioDecoder` decodes
a batch at a time. Measured in Chrome 158 on mbp (headless, release build,
16 kHz mono, chunks discarded as they come):

| File | Time | Script heap before → peak |
| --- | --- | --- |
| one hour of AAC in MP4 (44 MB, `moov` at the end) | 11.7 s | 14 MB → 159 MB |
| one hour of Opus in WebM (41 MB) | 15.2 s | 14 MB → 109 MB |

Where the browser has no WebCodecs, the container no demuxer or the codec
no decoder, a file up to 10 minutes (`WebExtractBackend.wholeDecodeLimit`)
is decoded whole by `decodeAudioData`; a longer one is refused as too long
for this browser (`MediaTooLong`), saying which of the three is missing.

### The demuxers

The browser's path and the native backend's lead-in read the containers
with this package's own Dart demuxers (`lib/src/demux/`), BSD-3 like the
rest of the package: MP4 and QuickTime (`moov` anywhere in the file, the
edit list with empty edits and media time, `esds`, `dOps`, `dfLa`,
QuickTime's version 1 and 2 sound descriptions) and WebM and Matroska
(EBML, cues, elements of unknown size, Xiph, EBML and fixed lacing,
`CodecDelay`, `DiscardPadding`). mp4box.js (BSD-3) was the candidate for MP4
and QuickTime; a demuxer of our own reads the same boxes for the sound
track in Dart, needs no JavaScript in the page, and serves the native
backend too, which a JavaScript library cannot. For WebM and Matroska the
same holds: the demuxer chosen is this package's own, BSD-3.

## Frames

| Platform | Exact frame | Key frame |
| --- | --- | --- |
| macOS, iOS | `AVAssetImageGenerator`, zero tolerance | infinite tolerance |
| Android | `MediaCodec` decoding up to the time (YUV to RGB in the plugin) | `MediaMetadataRetriever`, `OPTION_CLOSEST_SYNC` |
| Windows | Source Reader: the last frame starting at or before the time (the first frame's time read once and added) | the key frame the seek lands on |
| Linux | GStreamer's accurate seek to the middle of the frame shown at the time | key-unit seek |
| Web | a `<video>` element: the frame shown at the time, drawn when presented | the same (a browser has no key-frame seek) |

`frames` and `thumbnails` keep one reader open for every frame. Frames come
as JPEG or PNG, scaled down to `maxWidth`.

In the browser a page whose tab is hidden gets no frames: Chrome does not
load a `<video>` element's media in a hidden tab, and the reader gives up
after 30 s ("the video did not load within 30 s"). The sound does not
depend on it.

## Errors

The native side answers with a code: `unsupported` (the platform cannot
read the file; the message says why, e.g. "GStreamer is missing a plug-in
for this file: … (…)"), `notFound`, `tooLong`, `failed`. They become
`tom_media_extract`'s typed errors. `capabilities()` names what a platform
needs for some files (Linux: the GStreamer packages with the libav and bad
plug-ins).

## Testing

`test/` runs the converter, the extractor over `FakeExtractBackend`, and the
demuxers over the fixtures. The example's check (`example/lib/check.dart`)
runs on a device: `flutter run --dart-define=CHECK=true`, or
`flutter test integration_test`.
