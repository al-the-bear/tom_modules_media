# tom_media_capture_record

> **Attribution.** The Tom Framework is developed by Peter Nicolai Alexis Kyaw.
> These packages are BSD-3-Clause licensed.

Audio recording for the Tom media packages over the
[`record`](https://pub.dev/packages/record) plugin, on macOS, Windows, Linux,
iOS, Android and the web. `RecordAudioRecorder` implements
`tom_media_capture`'s `MediaAudioRecorder`. An application that records sound
alone depends on this package and gets no camera plugin.

## Features

- **Formats tested by starting.** `capabilities()` starts each format the
  platform offers for an instant and offers those that started: a platform
  may claim a format and fail (Opus on Apple's platforms, left out there).
  AAC-LC in M4A and WAV on every native platform, Opus (WebM) and WAV in the
  browser, Opus and FLAC where the platform has them.
- **The format as recorded.** A recording's rate, channels and duration are
  read back from its file's header: a mono microphone records mono whatever
  was asked.
- **WAV written by the package** from the raw sample stream, so WAV records
  on Linux without `ffmpeg`, and a WAV recording hands out its samples while
  it runs (`session.samples`), for a live transcript or analysis.
- **Permission** asked with a time limit of its own (an unanswered dialog
  does not hang the caller), refusal and a withdrawn permission reported.
- **Pause and resume**, live **levels** about ten times a second, and
  **interruptions**: a session the system ended (a call, a lost device, a
  withdrawn permission) says so in `ended` and keeps what was recorded.
- **Device choice** from `devices()`.
- **Linux:** `record` runs `parecord` (and `pactl`) and encodes with
  `ffmpeg`. A missing program is reported in words by `capabilities()`;
  without `ffmpeg` only WAV is offered, with `ffmpeg` named as what the
  others need.
- **Unavailable, not failing:** no microphone, no `parecord`, an unknown
  platform give an unavailable capability with a reason and a code.

## Installation

Add it from pub.dev:

```yaml
dependencies:
  tom_media_capture_record: ^0.1.0
```

Inside the Tom workspace the packages are taken by path (`path: ../tom_media_capture_record`).

What the platforms need in the application:

| Platform | Needs |
| --- | --- |
| macOS | `com.apple.security.device.audio-input` in both entitlement files, `NSMicrophoneUsageDescription` in `Info.plist` |
| iOS | `NSMicrophoneUsageDescription` in `Info.plist` |
| Android | `<uses-permission android:name="android.permission.RECORD_AUDIO" />` |
| Linux | `parecord` and `pactl` (pulseaudio-utils) installed; `ffmpeg` for AAC, Opus and FLAC |
| Windows, web | nothing |

## Quick start

```dart
import 'package:tom_media_capture_record/io.dart'; // web.dart in a browser

Future<MediaRecording?> recordFiveSeconds(String folder) async {
  final recorder = RecordAudioRecorder(host: IoRecordHost(folder: folder));
  final can = await recorder.capabilities();
  if (!can.available) {
    print(can.reason);
    return null;
  }
  await recorder.permission(request: true);
  final session = await recorder.start(
    const AudioRecordingSettings(format: AudioFileFormat.aacLc),
  );
  session.levels.listen((level) => print(level.meter()));
  await Future<void>.delayed(const Duration(seconds: 5));
  return session.stop(); // .mimeType, .sampleRate, .channels as recorded
}
```

The recorder takes a host for what `record` does not cover: `io.dart`'s
`IoRecordHost` writes files into a folder, `web.dart`'s `WebRecordHost`
keeps blobs and a WAV in memory. The example application
([example/](example/)) has a screen with a level meter, the record button
and the microphone to choose, and a check that records every format.

## Verified

The example's check recorded every format offered on 2026-11-30:

| Platform | Machine | Formats recorded and read back |
| --- | --- | --- |
| macOS 15.7 | mbp, five microphones | AAC-LC, FLAC, WAV |
| iOS 18.6 | simulator on mbp | AAC-LC, FLAC, WAV |
| Android 13 | emulator on mbp | AAC-LC, Opus, FLAC, WAV |
| Windows | legiondary01 | AAC-LC, FLAC, WAV |
| Linux | bigbeast, a private PulseAudio, no `ffmpeg` | WAV; the others reported as needing `ffmpeg` |
| Web | Chrome with its fake microphone | Opus (WebM), WAV |

Real phones, a Linux desktop with a real microphone, the permission dialogs
and unplugging a device are checked by hand.

## Documentation

- [doc/record_guide.md](doc/record_guide.md): how the recorder works per
  platform, its formats, WAV, the read-back, interruptions and testing.
- [doc/api/api_summary_index.md](doc/api/api_summary_index.md): the API
  summary.

## Licence check

Every package this one brings into an application, with its licence
(`flutter pub deps --no-dev`, the `LICENSE` file of each, 2026-11-30); none
is GPL, AGPL or LGPL:

| Package | Version | Licence |
| --- | --- | --- |
| `record`, `record_platform_interface`, `record_android`, `record_darwin`, `record_linux`, `record_web`, `record_windows` | 7.2.0, 2.2.0, 2.3.0, 2.0.0, 2.2.0, 2.2.0, 2.4.0 | BSD-3-Clause |
| `tom_media_capture`, `tom_media_model`, `tom_basics` | 0.1.1, 0.1.1, 3.4.0 | BSD-3-Clause |
| `web`, `plugin_platform_interface`, `async`, `characters`, `collection`, `crypto`, `fixnum`, `http`, `http_parser`, `meta`, `path`, `source_span`, `stack_trace`, `string_scanner`, `term_glyph`, `typed_data`, `vector_math`, `yaml_edit` | | BSD-3-Clause |
| `uuid`, `yaml` | 4.6.0, 3.1.4 | MIT |
| `material_color_utilities` | 0.13.0 | Apache-2.0 |

`record`'s native code uses each platform's own recorder (AVFoundation,
Android's `MediaRecorder` and `AudioRecord`, Media Foundation, the browser's
`MediaRecorder` and an `AudioWorklet`). On Linux it starts the installed
programs `parecord` and `ffmpeg`; they are run as programs, not linked,
and are the system's own.

## License

BSD 3-Clause. See [LICENSE](LICENSE).
