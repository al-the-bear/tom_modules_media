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
| Checks | every module's check as a button, with its figures and the lines its terminal run prints; *Run every automatic check*; the results of this run |
| Guided runs | the by-hand runs (`audiovideohand1`–`7` of the webwork quest), step by step |
| Report | this device's report: saved, shared, copied |

The screens and checks are `tom_media_demo_kit`'s; this application only
picks the implementations (`lib/services.dart`, `lib/platform/`) and
arranges the entries (`lib/sections.dart`).

## The checks

| Check | Lines | Holds |
| --- | --- | --- |
| Recording | `RECORD_CHECK`, `RECORD_CHECK_FAILURES` | every format the platform offers records and reads back |
| Camera | `CAMERA_CHECK`, `CAMERA_CHECK_FAILURES` | three seconds of video with sound from the default camera |
| Extraction | `EXTRACT_CHECK` per fixture, `EXTRACT_CHECK_FAILURES` | facts, sound and frames of the fixture videos |
| A long file | `EXTRACT_HOUR` | time and memory to read the whole sound of the test hour, written on the device (a 440 Hz tone; no video, as none of the modules encodes video), or of a picked file (a phone's camera video, a real hour of talk) |
| Transcription (sherpa-onnx) | `TRANSCRIPT_CHECK` per model, `TRANSCRIPT_CHECK_FAILURES` | the chosen models (whisper-base, whisper-small, parakeet-v3; each shown with its size and licence before the download) on the FLEURS fixtures, held to their word-error bounds |
| Apple's recognizer (macOS, iOS) | `APPLE_CHECK` | its word error rates per language, held to their bounds |
| Android's recognizer | `ANDROID_CHECK` | which languages it offers, and its word error rates (recorded, no bound measured yet) |
| Analysis | `ANALYSIS_CHECK` per fixture, `ANALYSIS_CHECK_FAILURES` | loudness, speech, speakers and sound events against the design's bounds |
| Whole chain | `EXAMPLE_CHECK` per step, `EXAMPLE_CHECK_FAILURES` | the sample video through every step |

The fixtures ship in `tom_media_demo_kit`; the models download from
sherpa-onnx's GitHub release the first time, their progress shown as the
check runs. The lines are written by the kit's `demoCheckLines`, the same
function the packages' examples print with.

## Guided runs and the report

Each by-hand run is a checklist of its DO steps: a step the app does opens
its check or screen; a step only the person sees (a permission dialog, an
incoming call, an unplugged headset) asks whether the recording went on,
paused or ended, whether its file plays, and what was seen. Steps done
outside the app (installing packages, `tccutil`, browser settings) say what
to do and take a note.

The check results and notes are kept on the device between starts
(`demo_session.json` in the app's support folder). The Report entry makes
the device's report as Markdown and JSON — the device page, every check
with its lines and the time it took, the guided notes, and every check line
again at the end — and saves it to the app's documents folder
(`tom_media_report_<platform>_<model>_<UTC time>Z.md` / `.json`), shares it
through the platform's share sheet, or copies it. An agent writes it into
the *Unmeasured, by hand* rows of the research document.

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
flutter test integration_test/checks_test.dart -d macos          # every automatic check, and the report
```

Run them one at a time: on macOS a second test file can start before the
first application has closed. Under `flutter test` on macOS the system
recognizer asks the terminal for its permission and macOS ends the
application, so `checks_test.dart` leaves Apple's check out (its line says
so); started from the app, it runs.

Bundle id `dev.tom.media.tomMediaDemo` (Apple), application id
`dev.tom.media.tom_media_demo` (Android); the app asks for the microphone,
the camera and, on Apple platforms, speech recognition.

## License

BSD 3-Clause. See [LICENSE](LICENSE).
