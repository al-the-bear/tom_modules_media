# Recording sound with record

How `RecordAudioRecorder` records on each platform. The contract it keeps
is `tom_media_capture`'s (its `capture_guide.md`); this guide says what this
implementation does within it.

## Construction

```dart
// A program with a file system: macOS, Windows, Linux, iOS, Android.
import 'package:tom_media_capture_record/io.dart';
final recorder = RecordAudioRecorder(host: IoRecordHost(folder: dir.path));

// The browser.
import 'package:tom_media_capture_record/web.dart';
final recorder = RecordAudioRecorder(host: WebRecordHost());
```

The host covers what `record` does not: where a recording is written, which
programs are installed, writing a WAV, reading a recording back. The default
entry point holds what is the same everywhere and reaches neither `dart:io`
nor `package:web`; an application with both kinds of build chooses the host
with a conditional import, as the example does.

## Formats

| Platform | Offered when they start | Left out |
| --- | --- | --- |
| macOS, iOS | AAC-LC, FLAC, WAV | Opus: `record` says it encodes it and the recording then fails to start |
| Android | AAC-LC, Opus, FLAC, WAV | |
| Windows | AAC-LC, FLAC, WAV | |
| Linux | AAC-LC, Opus, FLAC with `ffmpeg`; WAV always | |
| Web | Opus (in WebM), WAV | AAC: every browser records Opus |

`capabilities()` starts each candidate for an instant and throws the take
away; the answer is kept for the recorder's life. It needs the permission to
record: without it the formats the platform claims are listed, and `start`,
which needs the permission, runs the test first. A take running on the
recorder is never interrupted to test formats.

## WAV and the sample stream

WAV is written by this package: `record` delivers raw 16-bit samples, the
package writes them to a file (`FileWavSink`, header patched at the end) or,
in the browser, into memory (`MemoryWavSink`, handed back as
`MediaSource.bytes`). So:

- WAV records on Linux without `ffmpeg`;
- a WAV session hands out its samples (`session.samples`) as `AudioChunk`s
  of whole frames, and its levels are the peak of each tenth of a second;
- a platform that adjusts the format (Android records stereo where mono was
  asked) says so, and the chunks and the header follow.

With a compressed format the platform encodes, `samples` stays empty, and the
levels are the platform's.

## The format as recorded

At `stop()` the recording's header is read back (`readMediaHeader` of
`tom_media_model`): the `MediaRecording` carries the rate, channels and
duration the file has, not the settings. Seen on the platforms: AAC on a
Mac records two channels where one was asked; Android records AAC at
44.1 kHz where 16 kHz was asked.

## Permission

| Platform | `permission()` |
| --- | --- |
| Windows, Linux | `notApplicable`: a desktop program is not asked |
| macOS, iOS, Android, web | `granted`, or `notDetermined` until asked; with `request: true` the system's dialog, which ends after `timeout` with `notDetermined` when nobody answers, and `denied` on a refusal |

`record` cannot tell a refusal for good from one for now; a refused start is
a `MediaPermissionRefused`.

## Interruptions

`record` pauses a take when the system takes the microphone (a call) and
reports it; the session's `state` follows. When the platform ends the take
(a route change with no other device, an error), the session ends with
`ended` saying `deviceLost`, `interrupted`, `permissionRevoked` or `failed`,
and `stop()` gives what was recorded up to then.

## Linux

`record` runs `parecord` (from pulseaudio-utils) for every recording,
`pactl` for the devices, and `ffmpeg` to encode. `IoRecordHost` looks for
them on the `PATH`: without `parecord` recording is unavailable, without
`ffmpeg` only WAV is offered and `requirements` names `ffmpeg`.

A freshly started PulseAudio's first `parecord` delivers nothing for about
1.8 seconds and loses that sound; every later one delivers at once. On a
desktop the sound server runs long before an application records, so this
was seen only with a private server started for a check.

## Testing

`package:tom_media_capture_record/testing.dart` has `FakeRecordBackend`,
which stands in for `record` (permission, devices, claimed and failing
encoders, the bytes of a stream take, levels, a system end), and
`MemoryRecordHost`, which keeps files in memory. The package's tests run the
recorder against them; the example's integration test runs it against the
real plugin.
