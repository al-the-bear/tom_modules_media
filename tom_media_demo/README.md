# Tom Media Demo

> **Attribution.** The Tom Framework is developed by Peter Nicolai Alexis Kyaw.
> These packages are BSD-3-Clause licensed.

Every Tom media module in one application: record sound and video,
extract a file's facts, sound and pictures, transcribe with every engine of
the platform side by side, analyse, run the whole chain, and hold every
module to its bounds. The device page's text heads every report, so a
figure is never read without the machine it was measured on. Not
published.

## The entries

| Entry | What it does |
| --- | --- |
| Device | platform, OS version, model, processors, memory and the app's version |
| Record | sound in every format the platform offers, with the level meter |
| Camera | video with sound from each camera, with its live picture |
| Extract | a fixture video's facts, sound and frames |
| Transcribe | the speech fixtures with sherpa-onnx's models and, on Apple platforms and Android, the system recognizer |
| Analyse | loudness, waveform, spectrogram, speech, speakers and sound events |
| Whole chain | record or take the sample, extract, transcribe, analyse, export SRT and WebVTT |
| Checks | every module's check; the reports of this run, to copy |

The screens and checks are `tom_media_demo_kit`'s; this application only
picks the implementations (`lib/services.dart`, `lib/platform/`) and
arranges the entries (`lib/sections.dart`).

## Running

```sh
flutter run -d macos                                   # or ios, android, windows, linux
flutter run -d chrome --dart-define=MIRROR=http://localhost:8765/
```

The models come from the sherpa-onnx project's release files on GitHub; a
browser needs a mirror with CORS headers (`MIRROR`), as
`tom_media_example`'s README describes. `THREADS` sets sherpa-onnx's
threads (default 2).

```sh
flutter test                              # the shell: every entry, the checks list, the report
flutter test integration_test/start_test.dart -d macos           # the app starts and every entry opens
flutter test integration_test/analysis_check_test.dart -d macos  # the Analysis check, as the Checks page runs it
```

Run them one at a time: on macOS a second test file can start before the
first application has closed.

Bundle id `dev.tom.media.tomMediaDemo` (Apple), application id
`dev.tom.media.tom_media_demo` (Android); the app asks for the microphone,
the camera and, on Apple platforms, speech recognition.

## License

BSD 3-Clause. See [LICENSE](LICENSE).
