# tom_media_example

The Tom media modules working together, the way an application uses them,
with every implementation to choose from:

1. **Source:** record sound (`tom_media_capture_record`) or a video
   (`tom_media_capture_camera`), take the sample video, or open a file
   (*A file*): one of those put into the application's own folder, which
   the panel names and lists — on Android its external files folder
   (`adb push <file> /sdcard/Android/data/dev.tom.media.tom_media_example/files/`),
   on iOS its documents folder (the Files app, or Finder's file sharing),
   elsewhere its documents folder — or any path or URL typed in (in the
   browser a URL, relative to the page). The status line says how long
   each step took.
2. **Extraction** (`tom_media_extract_platform`): the file's facts, its sound
   at 16 kHz mono and a strip of eight frames.
3. **Transcripts side by side:** every engine the example knows, on the same
   recording, each with the time it took — sherpa-onnx with Parakeet v3,
   Whisper base and Whisper small (`tom_media_transcribe_sherpa`), Apple's
   recognizer (`tom_media_transcribe_apple`) and Android's
   (`tom_media_transcribe_android`). An engine that cannot run on the
   platform is listed with its reason; a model not yet downloaded with its
   size, its licence and a button that fetches it with progress.
4. **Analysis:** levels, EBU R128 loudness per channel, true peak, waveform
   and spectrogram (`tom_media_analysis_dart`); speech stretches, who speaks
   when (with the number of speakers when it is known) and sound events
   (`tom_media_analysis_sherpa`).
5. **Transcript:** the chosen one joined with the speakers, shown with
   `tom_media_ui`'s transcript, waveform and spectrogram views (a tap moves
   the position in all three), exported as SRT and WebVTT (copied, and
   written to `exports/` of the support directory or downloaded in the
   browser).

The licences and attributions of the models fetched are behind the scales
in the app bar. `publish_to: none`: this is an example, not a package.

## Where the code is

The chain's logic, screen and check are in `tom_media_demo_kit`
(`package:tom_media_demo_kit/chain.dart`), over the API packages only and
shared with the demo application. This example is what an application adds
to them: the implementations it picks, handed over as the kit's
`ChainPlatform`.

| File | Holds |
| --- | --- |
| `lib/main.dart` | The application: the chain's screen, or with `CHECK=true` its check, over `ExampleChainPlatform`. |
| `lib/chain_platform.dart` | `ExampleChainPlatform`: the implementations picked — recorders, camera, extractor, every transcript engine, the analyzers, the model store. |
| `lib/platform*.dart` | What differs in the browser: where models, recordings and exports go, the folder files are opened from, the camera recorder. |
| `../tom_media_demo_kit/lib/src/chain/` | The chain (`chain.dart`), its check (`check.dart`), the screen and its views, the recording panels, and the seam (`platform.dart`). |

## Running

```sh
flutter run -d macos                                   # or linux, windows, an iOS simulator, an Android device
flutter run -d chrome --dart-define=MIRROR=http://localhost:8765/
```

The models come from the sherpa-onnx project's release files on GitHub.
A browser needs a mirror holding the same files with CORS headers (GitHub's
release downloads send none): `silero_vad.onnx`,
`3dspeaker_speech_campplus_sv_en_voxceleb_16k.onnx` and the archives
`sherpa-onnx-nemo-parakeet-tdt-0.6b-v3-int8.tar.bz2`,
`sherpa-onnx-whisper-base.tar.bz2`, `sherpa-onnx-whisper-small.tar.bz2`,
`sherpa-onnx-pyannote-segmentation-3-0.tar.bz2` and
`sherpa-onnx-ced-mini-audio-tagging-2024-04-19.tar.bz2`, in one folder. The
Android emulator reaches the host as `10.0.2.2`.

## The check

`--dart-define=CHECK=true` runs the whole chain on the sample video and
holds every result to a bound:

| Step | Held to |
| --- | --- |
| Extraction | 320×240 video, 61.16 s of sound (±0.1 s), eight frames with pictures |
| Transcripts | each sherpa-onnx model and each platform recognizer that is available: word error rate against the text read, at most the bound of its measurements on the same passage (Parakeet 22 %, Whisper base 17 %, Whisper small 12 %, Apple's and Android's 21 %); no engine sends sound off the device |
| Loudness | FFmpeg's `ebur128` on the same file: integrated −24.9 LUFS ±0.5, loudness range 9.0 LU ±1.0 |
| Speech stretches | F1 at least 0.91 against the marked stretches |
| Speakers | told there are two: two found, diarization error rate at most 0.23 |
| Sound events | the likeliest is Speech; in the browser, a reason instead |
| Join and export | at least half the segments carry a speaker; the SRT and WebVTT have their header and cues |
| Licences | Parakeet fetched with its attribution |
| Recording (`RECORD=true`) | three seconds recorded from the default microphone: at least one second, and the extraction reads back as much as the recording says it holds (±0.15 s) |

Each result is printed as `EXAMPLE_CHECK <step> {json}`, the failures last
as `EXAMPLE_CHECK_FAILURES [...]`; on a native platform the same lines go to
`example_check.log` in the application's support directory. Other
`--dart-define`s: `MODELS` (the sherpa-onnx model ids to transcribe with,
default `whisper-base-int8,parakeet-tdt-0.6b-v3-int8`), `MIRROR`, `THREADS`
(default 2), `RECORD`, `PLATFORM_RECOGNIZERS=false` (leave Apple's and
Android's recognizers out where nobody can answer their permission dialog),
`EXIT=true` (end the application after the check).

```sh
flutter test integration_test/chain_test.dart -d windows   # the check as a test
flutter test integration_test/screen_test.dart -d windows  # the screen driven as a user would
```

On macOS Apple's recognizer asks for the Speech Recognition permission,
and macOS asks it of the process that started the application. Under
`flutter test` that is the editor or the terminal, which has no usage
description, and macOS ends the application; so the check runs as an
application:

```sh
flutter build macos --dart-define=CHECK=true
open build/macos/Build/Products/Release/tom_media_example.app
```

`screen_test.dart` leaves Apple's recognizer out for that reason; the check
covers it. It checks that the analysis shows tempo and key (none for the
sample, which is speech), and it records about three seconds of sound and
of video on the screen, with the recording and camera modules' panels, and checks that each
recording is extracted in the sample's place; it needs a microphone and a
camera.

## Results

RESULTS_PLACEHOLDER

## The sample video

`tom_media_demo_kit/assets/chain/speech_two.mp4`: six readers, men and
women in turn, reading a FLEURS passage (Google, CC-BY-4.0) over FFmpeg's test picture; how it was
made and its reference values are in
[its README](../tom_media_demo_kit/assets/chain/README.md).

## License

BSD 3-Clause. See [LICENSE](LICENSE).
