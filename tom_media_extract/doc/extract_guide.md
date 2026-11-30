# Extraction: the contract

What an application may rely on and what an implementation of
`tom_media_extract` has to do. The symbols are listed in
[api/api_summary_media_extract.md](api/api_summary_media_extract.md); the
values (`MediaSource`, `MediaInfo`, `AudioChunk`, `PcmFormat`, `MediaFrame`)
are those of `tom_media_model`, which this package exports.

## Capabilities

`capabilities()` answers an `ExtractorCapabilities`:

| Field | Meaning |
| --- | --- |
| `available`, `code`, `reason` | whether extraction is possible here, else why |
| `audio`, `frames` | which of the two is offered |
| `streamsLongMedia` | whether a long file is read in pieces; where it is not, the whole track is decoded into memory and a long file is refused |
| `requirements` | what has to be installed for files that do not open now (decoder plug-ins on Linux) |

## Sound

`audio(source, format:, start:, duration:)` is a stream of `AudioChunk`s:

- in the `PcmFormat` asked for, whatever the file's own rate and channels;
- each chunk starting where the one before ended;
- a range exact to the sample: `start` and `duration` cut inside a decoded
  buffer, so neighbouring ranges neither overlap nor leave a gap;
- ending where the sound ends, which need not be where `MediaInfo.duration`
  says. Read to the end of the stream.

Cancelling the subscription, or the token, stops the decoding.
`onProgress` is told the media time done against the stated duration.

`audioToWav` writes the same sound as a 16-bit WAV file at `path`, or gives
a `MediaSource.bytes` where the platform has no files.

## Frames

| Call | Gives |
| --- | --- |
| `frame(source, at:)` | the frame shown at `at` (`exact: true`, the default), or the nearest key frame (`exact: false`), which is faster |
| `frames(source, times:)` | the frames at those times in order, as a stream, with the file opened once |
| `thumbnails(source, count:, width:)` | `count` pictures from key frames, spread evenly, `width` pixels wide |

A `MediaFrame` says the time of the frame it is and whether it is exact.
`maxWidth` scales while decoding. `format` is JPEG unless asked otherwise.

Two helpers give times: `thumbnailTimes(duration, count)` (the middle of
each of `count` equal parts) and `intervalTimes(interval, end:)`.

## What cannot be read

Every call fails with a typed error, never with an empty result:

| Error | When |
| --- | --- |
| `MediaUnsupported` | the platform cannot open the container or has no decoder for a codec; `detail` carries the platform's sentence; also a frame asked of a file without a picture |
| `MediaUnavailable` | extraction is not possible here at all, or a long file where `streamsLongMedia` is false |
| `MediaFailed` | decoding started and the platform reported a failure |
| `TomOperationCancelled` | the token was cancelled |

Which containers open differs per platform, and an application shows the
message rather than guess from a file's extension.

## Testing with the fake

`package:tom_media_extract/testing.dart` exports the API and
`FakeMediaExtractor`, which decodes nothing:

```dart
final extract = FakeMediaExtractor(
  mediaInfo: const MediaInfo(
    hasAudio: true,
    hasVideo: false,
    duration: Duration(minutes: 2),
  ),
)..unsupported[const MediaSource.file('clip.webm')] = 'no track found';
```

- Every source has the facts in `mediaInfo` and a sound of that duration,
  silent unless `sample` gives values, yielded in chunks of `chunk`.
- A frame is a tiny picture whose bytes carry the time asked for, so a test
  can tell frames apart.
- A source in `unsupported` fails as an unreadable file does.
- `calls` lists what was called.
