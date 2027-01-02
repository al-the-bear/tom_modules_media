# Tom Media Modules

Reusable libraries for recording audio and video, extracting sound and
frames from video, transcripts, and audio analysis, on macOS, Windows,
Linux, iOS, Android and the web. No playback. Permissive licences only: no
GPL, AGPL or LGPL, in Dart, in native code or in a model.

> **Attribution.** The Tom Framework is developed by Peter Nicolai Alexis Kyaw.
> These packages are BSD-3-Clause licensed.

## How the packages are cut

One API package per capability, and every implementation in a package of
its own. An application names the implementations it wants in its
`pubspec.yaml` and gets the binaries of those alone: an application that
shows a loudness figure ships no speech engine, an audio-only application
ships no camera plugin.

- An **API package** is plain Dart and holds interfaces, settings and
  descriptions. It depends on `tom_media_model` only and has fakes of its
  interfaces in `testing.dart`.
- An **implementation** depends on its API package and on what it wraps. No
  implementation depends on another, except the two over sherpa-onnx on the
  shared engine package.
- The values every package exchanges (a media source, sound as chunks, a
  transcript) are in `tom_media_model`.

Every implementation answers `capabilities()` before anything is started:
available or not, and when not, a reason in words. A call made anyway fails
with a typed error (`MediaUnavailable`, `MediaUnsupported`,
`MediaPermissionRefused`, `MediaNoDevice`), never with a platform exception.

## The packages

Sixteen packages make up the group, all in this repository and all on pub.dev.

| Package | Kind | Holds | On pub.dev |
| --- | --- | --- | --- |
| [`tom_media_model`](tom_media_model/) | plain Dart | The shared values: media sources, audio formats and sample chunks, frames, recordings, transcripts (text, SRT, WebVTT, speakers), analysis results (tempo and key included), capabilities, typed errors; JSON for every value. | [0.2.1](https://pub.dev/packages/tom_media_model) |
| [`tom_media_model_store`](tom_media_model_store/) | plain Dart | Fetching, verifying, caching and listing model files, with their licences and attributions; a folder on disk or the browser's origin-private file system. | [0.1.0](https://pub.dev/packages/tom_media_model_store) |
| [`tom_media_capture`](tom_media_capture/) | plain Dart, API | The recorder interfaces for audio and video, capabilities, sessions, permission states. | [0.1.1](https://pub.dev/packages/tom_media_capture) |
| [`tom_media_capture_record`](tom_media_capture_record/) | Flutter, implementation | Audio recording over `record`; a WAV writer. | [0.1.0](https://pub.dev/packages/tom_media_capture_record) |
| [`tom_media_capture_camera`](tom_media_capture_camera/) | Flutter, implementation | Video with sound over `camera` and `camera_desktop`; the camera preview. | [0.1.1](https://pub.dev/packages/tom_media_capture_camera) |
| [`tom_media_extract`](tom_media_extract/) | plain Dart, API | The extractor interface: a file's facts, sound as chunks or a file, frames, thumbnail strips. | [0.1.0](https://pub.dev/packages/tom_media_extract) |
| [`tom_media_extract_platform`](tom_media_extract_platform/) | Flutter plugin, implementation | Native code over each platform's decoders; WebCodecs over its own demuxers and Web Audio in the browser; sound exact to the sample. | [0.1.2](https://pub.dev/packages/tom_media_extract_platform) |
| [`tom_media_transcribe`](tom_media_transcribe/) | plain Dart, API | The transcriber interface and the description of an engine (languages, word times, where the sound goes). | [0.1.0](https://pub.dev/packages/tom_media_transcribe) |
| [`tom_media_transcribe_sherpa`](tom_media_transcribe_sherpa/) | Flutter, implementation | Transcripts with Whisper and Parakeet over sherpa-onnx, and the catalogue of their models. | [0.1.0](https://pub.dev/packages/tom_media_transcribe_sherpa) |
| [`tom_media_transcribe_apple`](tom_media_transcribe_apple/) | Flutter plugin, implementation | Apple's Speech framework over a file (macOS, iOS), on the device only. | [0.1.0](https://pub.dev/packages/tom_media_transcribe_apple) |
| [`tom_media_transcribe_android`](tom_media_transcribe_android/) | Flutter plugin, implementation | Android's `SpeechRecognizer` over a file, on the device only. | [0.1.0](https://pub.dev/packages/tom_media_transcribe_android) |
| [`tom_media_analysis`](tom_media_analysis/) | plain Dart, API | The analyzer interfaces: signal figures, tempo and key, speech stretches, speakers, sound events. | [0.1.1](https://pub.dev/packages/tom_media_analysis) |
| [`tom_media_analysis_dart`](tom_media_analysis_dart/) | plain Dart, implementation | Peak, RMS, EBU R128 loudness per channel, true peak, waveform, spectrogram over `fftea`; the tempo and key of music; streamed. | [0.1.2](https://pub.dev/packages/tom_media_analysis_dart) |
| [`tom_media_analysis_sherpa`](tom_media_analysis_sherpa/) | Flutter, implementation | Speech stretches, who speaks when, sound events (not in the browser), over sherpa-onnx; the catalogue of their models. | [0.1.0](https://pub.dev/packages/tom_media_analysis_sherpa) |
| [`tom_media_sherpa`](tom_media_sherpa/) | Flutter, shared by the two sherpa implementations | Starting the engine, running it off the UI thread (an isolate, a Web Worker), the voice activity detector with level evening, speaker diarization, sound-event tagging. | [0.2.0](https://pub.dev/packages/tom_media_sherpa) |
| [`tom_media_ui`](tom_media_ui/) | Flutter | Widgets over `tom_media_model` alone: level meter, record button, device picker, transcript view, waveform with speech and speaker marks, spectrogram. | [0.3.0](https://pub.dev/packages/tom_media_ui) |

Each package has its own README, changelog, guide (`doc/`), API summary
(`doc/api/`) and example. An application takes them from pub.dev; inside
the workspace they are taken by path.

Beside the group, unpublished (`publish_to: none`):

| Package | Kind | Holds |
| --- | --- | --- |
| [`tom_media_example`](tom_media_example/) | application | How an application uses the modules: the whole chain on one screen. See [The example application](#the-example-application). |
| [`tom_media_demo`](tom_media_demo/) | application | Every module in one application, with the checks of the by-hand runs and a device page that heads every report. See [The demo application](#the-demo-application). |
| [`tom_media_demo_kit`](tom_media_demo_kit/) | Flutter, over the API packages only | The screens, checks and fixtures the examples and the demo share; a host passes in its implementations. |
| [`tom_media_demo_server`](tom_media_demo_server/) | server (`tom_core_server`), not published | The demo's web build, a mirror of its model files with CORS headers and its storage on GitHub with the server's token, from one HTTPS origin; deployed on bigbeast. |
| [`tom_media_build`](tom_media_build/) | Dart tool | The manually driven CI of this repository. |

## An application picks its implementations

An application depends on the implementations it wants and on nothing
else; the API packages and the model come with them. A note-taking
application that records sound, transcribes it on the device and shows a
waveform names four:

```yaml
dependencies:
  tom_media_capture_record: ^0.1.0   # recording sound
  tom_media_transcribe_sherpa: ^0.1.0 # transcripts (brings tom_media_sherpa, tom_media_model_store)
  tom_media_analysis_dart: ^0.1.2    # levels, loudness, waveform, tempo, key
  tom_media_ui: ^0.3.0               # the widgets
```

It ships no camera plugin, no extraction plugin, no platform recognizer
and no sound-event model. Each step is a few calls; the example
application's `lib/chain.dart` has the whole chain:

```dart
final MediaModelStore store = folderModelStore(modelsFolder);
final SherpaEngine engine = await SherpaEngine.start();
final PlatformMediaExtractor extractor = PlatformMediaExtractor();

final MediaInfo info = await extractor.info(source);
final List<MediaFrame> strip = await extractor.thumbnails(source, count: 8);

final SherpaTranscriber transcriber = SherpaTranscriber(
  await store.fetch(SherpaSpeechModels.parakeetV3, onProgress: show),
  vad: await store.fetch(sileroVad),
  engine: engine,
);
final MediaTranscript transcript = await transcriber.transcribe(
  extractor.audio(source),
  language: 'en-US',
);

final AudioAnalysis levels = await DartSignalAnalyzer().analyze(
  extractor.audio(source, format: PcmFormat(sampleRate: 48000, channels: 2)),
);
final List<SpeakerTurn> turns = await SherpaSpeakerAnalyzer(
  segmentation: await store.fetch(SherpaAnalysisModels.speakerSegmentation),
  embedding: await store.fetch(SherpaAnalysisModels.speakerEmbedding),
  engine: engine,
).separate(extractor.audio(source));

final String srt = transcript.withSpeakers(turns).toSrt();
```

Where one capability has several implementations, an application may
depend on more than one and choose at run time: each answers
`capabilities()` (available, or a reason in words) and describes itself
(`TranscriberDescription`: its languages, word times, confidence, and
`sendsAudio`).

| Capability | API package | Implementations |
| --- | --- | --- |
| Recording sound | `tom_media_capture` | `tom_media_capture_record` |
| Recording video with sound | `tom_media_capture` | `tom_media_capture_camera` |
| A file's facts, sound and frames | `tom_media_extract` | `tom_media_extract_platform` |
| Transcripts | `tom_media_transcribe` | `tom_media_transcribe_sherpa` (every platform), `tom_media_transcribe_apple` (macOS, iOS), `tom_media_transcribe_android` (Android 13 and later) |
| Levels, loudness, waveform, spectrogram | `tom_media_analysis` | `tom_media_analysis_dart` (plain Dart: also a command-line tool or a server) |
| Tempo and key of music | `tom_media_analysis` | `tom_media_analysis_dart` |
| Speech stretches, who speaks when, sound events | `tom_media_analysis` | `tom_media_analysis_sherpa` |

## Platforms

| Capability | macOS | iOS | Android | Windows | Linux | Web |
| --- | --- | --- | --- | --- | --- | --- |
| Recording sound | AVFoundation | AVFoundation | MediaRecorder | Media Foundation | `parecord` and `ffmpeg` (WAV without `ffmpeg`) | MediaRecorder |
| Recording video | AVFoundation | AVFoundation | CameraX | Media Foundation | GStreamer | MediaRecorder (WebM) |
| Extraction | AVFoundation | AVFoundation | MediaExtractor, MediaCodec | Media Foundation | GStreamer | Web Audio; WebCodecs with this package's demuxers for long media |
| Transcripts by sherpa-onnx | yes | yes | yes | yes | yes | yes, in a Web Worker |
| The platform's recognizer | Apple's | Apple's | Android's | none | none | none |
| Levels and loudness | yes | yes | yes | yes | yes | yes |
| Speech stretches, speakers | yes | yes | yes | yes | yes | yes |
| Sound events | yes | yes | yes | yes | yes | **no** |

What a platform lacks is reported, not thrown at random: `capabilities()`
says so with a reason, and a call made anyway fails with a typed error.
The gaps:

- **Sound events in the browser:** sherpa-onnx's WebAssembly build has no
  audio tagging.
- **A platform recognizer on Windows, Linux and the web:** none takes a
  file. Apple's is unavailable with the system's reason where Dictation is
  off or Speech Recognition refused; Android's below Android 13 and without
  the on-device pack for the language.
- **Containers:** WebM and MKV are not read on macOS and iOS; MP4, MOV and
  MKV on Linux need `gstreamer1.0-libav` and `gstreamer1.0-plugins-bad`;
  HEVC on Windows needs the HEVC decoder. The error names what is missing.
- **Compressed recordings on Linux** need `ffmpeg`; WAV is recorded
  without it.
- **Opus recording** is not offered on macOS and iOS.
- **Not in this version anywhere:** tempo and key, transcripts by a cloud
  service, a description of the sound by an AI model (an application gives
  the transcript and the figures as text to its own model).

The measurements the packages' checks and bounds rest on are in
[doc/media_measurements.md](doc/media_measurements.md).

## Models

No package holds a model file. Each sherpa-onnx implementation has a
catalogue (`SherpaSpeechModels`, `SherpaAnalysisModels`, and `sileroVad`):
per model its files with URL, size and SHA-256, its licence and the
attribution its licence asks for. `tom_media_model_store` fetches them on
the application's call, with progress and cancellation, checks each file's
size and SHA-256 before it is used, and keeps them in a folder on disk
(`io.dart`) or the browser's origin-private file system (`web.dart`), so a
model is downloaded once per device or browser.

| Model | For | Download | Licence |
| --- | --- | --- | --- |
| Parakeet TDT 0.6b v3 (int8) | transcripts in English and 24 European languages, word times | 487 MB | CC-BY-4.0, attribution |
| Whisper base, small (int8) | transcripts in 99 languages | 208 MB, 639 MB | MIT |
| Silero VAD | speech stretches; cuts long sound for a transcript | 0.6 MB | MIT |
| pyannote segmentation 3.0 (int8), 3D-Speaker CAM++ | who speaks when | 1.5 MB, 28 MB | MIT, Apache-2.0 |
| CED mini (int8) | sound events | 10.5 MB | Apache-2.0 |

The catalogue names the sherpa-onnx project's release files on GitHub. An
application may give its own base URL instead (`baseUrl:`), a mirror that
holds the same files; the checksums still hold. A browser needs one:
GitHub's release files carry no CORS headers. A model already on disk is
opened by its path.

## Licences

Every package of the group is BSD 3-Clause. Everything they depend on is
permissive, in Dart, in native code and in the models: no GPL, AGPL or
LGPL. The third-party parts are `record` and `camera` (BSD-3),
`camera_desktop` (MIT), `sherpa_onnx` (Apache-2.0, with ONNX Runtime,
MIT), `fftea` (Apache-2.0) and the models above. Each package's README
records the licence check of its dependencies, and of its catalogue's
models where it has one.

One model asks for attribution: Parakeet v3 (CC-BY-4.0). An application
shows `store.licences()` (each model fetched, with its licence and
attribution text, `ModelLicence.toText()`) on its licence page.

## Privacy

No package of this version sends sound, a transcript or a figure off the
device. Every transcript engine says where the sound goes
(`TranscriberDescription.sendsAudio`), and every one says `false`:

- sherpa-onnx runs in the application's process (an isolate, a Web
  Worker).
- Apple's recognizer is required to run on the device
  (`requiresOnDeviceRecognition`).
- Android's is refused unless the on-device pack for the language is
  installed, so no sound reaches Google's service.

The only network traffic is a model's download, on the application's call,
from the catalogue's URLs or the application's mirror. Recording asks for
the platform's microphone and camera permissions; Apple's recognizer for
Speech Recognition.

## The example application

[`tom_media_example`](tom_media_example/) puts every implementation
together, as an application would:

1. **Source:** a recording of sound or of a video, or the sample video
   (six FLEURS readers, men and women in turn, over a test picture).
2. **Extraction:** the file's facts, its sound and a strip of frames.
3. **Transcripts side by side:** every engine of the platform (sherpa-onnx
   with each model, Apple's recognizer, Android's) on the same recording,
   each with the time it took; an engine that cannot run here is listed
   with its reason, a model not downloaded with its size and a button.
4. **Analysis:** levels and loudness, speech stretches, who speaks when,
   sound events, waveform and spectrogram.
5. **Transcript:** the chosen one joined with the speakers, exported as SRT
   and WebVTT.

`--dart-define=CHECK=true` runs the whole chain on the sample video and
holds every result to a bound; its README has the commands per platform
and the results.

## The demo application

[`tom_media_demo`](tom_media_demo/) is the application the by-hand runs
use on each device: one entry per module (Record, Camera, Extract,
Transcribe, Analyse, Whole chain), the checks of every module in one list
with the reports of the run, and a device page (platform, OS version,
model, processors, memory, app version) whose text heads every report. It
has the platform folders of iOS, Android, macOS, Windows, Linux and the
web; it is started and checked on macOS so far. Its screens and
checks are [`tom_media_demo_kit`](tom_media_demo_kit/)'s, which the
packages' examples use too, so a screen is written once and works with
whichever implementation a host hands it. In a browser it is served by
[`tom_media_demo_server`](tom_media_demo_server/), which also mirrors the
model files with CORS headers and opens and saves on GitHub for it.

## Working in this repository

```bash
cd tom_media_model
dart analyze
testkit :test
```

The repository's manual CI is [`tom_media_build`](tom_media_build/),
started by a person, never scheduled:

```bash
buildkit -p MEDBUILD :tool ci -- :all   # analyze and test every package and example, build the demo
```

A package's `test/package_shape_test.dart` holds its place in the design:
its dependencies, that its entry points reach nothing platform-specific,
and its licence.

## License

BSD 3-Clause. See [LICENSE](LICENSE).

## Disclaimer

This software is provided "as is", without warranty of any kind, express or
implied, including but not limited to the warranties of merchantability and
fitness for a particular purpose. In no event shall the authors, copyright
holders or contributors be liable for any claim, damages or other liability
arising from, out of or in connection with the software or its use. This
section summarises the warranty and liability disclaimer of the licence;
the licence text in [LICENSE](LICENSE) governs.
