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

Sixteen packages make up the group. Those marked *present* are in this
repository; the others are designed and not yet written.

| Package | Kind | Holds | State |
| --- | --- | --- | --- |
| [`tom_media_model`](tom_media_model/) | plain Dart | The shared values: media sources, audio formats and sample chunks, frames, recordings, transcripts (text, SRT, WebVTT, speakers), analysis results, capabilities, typed errors; JSON for every value. | present |
| [`tom_media_model_store`](tom_media_model_store/) | plain Dart | Fetching, verifying, caching and listing model files, with their licences and attributions; a folder on disk or the browser's origin-private file system. | present |
| [`tom_media_capture`](tom_media_capture/) | plain Dart, API | The recorder interfaces for audio and video, capabilities, sessions, permission states. | present |
| [`tom_media_capture_record`](tom_media_capture_record/) | Flutter, implementation | Audio recording over `record`; a WAV writer. | present |
| [`tom_media_capture_camera`](tom_media_capture_camera/) | Flutter, implementation | Video with sound over `camera` and `camera_desktop`; the camera preview. | present |
| [`tom_media_extract`](tom_media_extract/) | plain Dart, API | The extractor interface: a file's facts, sound as chunks or a file, frames, thumbnail strips. | present |
| [`tom_media_extract_platform`](tom_media_extract_platform/) | Flutter plugin, implementation | Native code over each platform's decoders; WebCodecs over its own demuxers and Web Audio in the browser; sound exact to the sample. | present |
| [`tom_media_transcribe`](tom_media_transcribe/) | plain Dart, API | The transcriber interface and the description of an engine (languages, word times, where the sound goes). | present |
| [`tom_media_transcribe_sherpa`](tom_media_transcribe_sherpa/) | Flutter, implementation | Transcripts with Whisper and Parakeet over sherpa-onnx, and the catalogue of their models. | present |
| [`tom_media_transcribe_apple`](tom_media_transcribe_apple/) | Flutter plugin, implementation | Apple's Speech framework over a file (macOS, iOS), on the device only. | present |
| [`tom_media_transcribe_android`](tom_media_transcribe_android/) | Flutter plugin, implementation | Android's `SpeechRecognizer` over a file, on the device only. | present |
| [`tom_media_analysis`](tom_media_analysis/) | plain Dart, API | The analyzer interfaces: signal figures, speech stretches, speakers, sound events. | present |
| [`tom_media_analysis_dart`](tom_media_analysis_dart/) | plain Dart, implementation | Peak, RMS, EBU R128 loudness per channel, true peak, waveform, spectrogram over `fftea`, streamed. | present |
| [`tom_media_analysis_sherpa`](tom_media_analysis_sherpa/) | Flutter, implementation | Speech stretches, who speaks when, sound events (not in the browser), over sherpa-onnx; the catalogue of their models. | present |
| [`tom_media_sherpa`](tom_media_sherpa/) | Flutter, shared by the two sherpa implementations | Starting the engine, running it off the UI thread (an isolate, a Web Worker), the voice activity detector with level evening, speaker diarization, sound-event tagging. | present |
| [`tom_media_ui`](tom_media_ui/) | Flutter | Widgets over `tom_media_model` alone: level meter, record button, device picker, transcript view, waveform with speech and speaker marks, spectrogram. | present |

Each package has its own README, changelog, guide (`doc/`), API summary
(`doc/api/`) and example. Inside the workspace they are taken by path.

## Working in this repository

```bash
cd tom_media_model
dart analyze
testkit :test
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
