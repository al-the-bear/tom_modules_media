# tom_media_demo_kit

> **Attribution.** The Tom Framework is developed by Peter Nicolai Alexis Kyaw.
> These packages are BSD-3-Clause licensed.

The screens, checks and fixtures of the Tom media modules, shared by the
package examples and the demo application (`tom_media_demo`). Not
published.

## Over the API packages only

The kit depends on the API packages (`tom_media_model`,
`tom_media_capture`, `tom_media_extract`, `tom_media_transcribe`,
`tom_media_analysis`), on `tom_media_analysis_dart` (pure Dart) and on
`tom_media_ui` — never on an implementation. A host passes in the
implementations it picked: an example its own one, the demo every one.
Taking the kit therefore adds no plugin and no native library to an
application, and a screen of the kit is already a component that works
with whichever implementation is handed to it.

| Library | Screens | Checks | What the host passes |
| --- | --- | --- | --- |
| `record.dart` | `AudioRecorderPanel`: devices, formats, level meter, recording; `onRecorded` hands each recording on, `scrollable: false` makes it a column in a host that scrolls (the whole chain records with it) | `runAudioRecorderCheck`: every format records and reads back | a `MediaAudioRecorder` |
| `camera.dart` | `CameraRecorderPanel`: cameras, live picture, recording, the check; `onRecorded` and `scrollable` as the sound panel's (the whole chain films with it); `VideoCameraPreview` | `runCameraCheck`: a recording with its sound, from the live camera | a `MediaVideoRecorder` and a `VideoCameraOpener` (the implementation's camera wrapped in `OpenedVideoCamera`, the live picture the API does not have) |
| `extract.dart` | `ExtractFixtureView`: facts, tone and frames of a fixture | `runExtractionCheck` (`ExtractionCheckPage`), `measureLongRead` (time and memory for a long file) | a `MediaExtractor` |
| `transcribe.dart` | `FixtureTranscriptionPanel`, `LanguageAvailabilityList` | `runTranscriptionCheck`: word error rate per fixture against `measuredWerBounds`, work per second, speakers; `runAvailabilityCheck` | `NamedTranscriber`s: a name, a `TranscriberOpener`, the bounds |
| `analysis.dart` | `AnalysisView`: levels, tempo and key (each with its second candidate and confidence, *none* where there is none), waveform, spectrogram, speech, speakers, sound events; `MusicFiguresView` | `runAnalysisCheck` (`AnalysisCheckPage`) against the design's bounds, the generated music at its tempo (either candidate within 4 %) and key (either candidate), no key in speech | a `MediaExtractor`, an `AnalysisModelsOpener` and a `MusicAnalyzerFactory` (`DartMusicAnalyzer.new` in the examples and the demo) |
| `chain.dart` | `ChainScreen` (it records with `record.dart`'s and `camera.dart`'s panels; its analysis shows tempo and key), `ChainCheckScreen`, the result views | `runChainCheck`: the sample video through every step | a `ChainPlatform` (processors with their music analyzer, recorders, camera, exports) |

What every library shares is `tom_media_demo_kit.dart`: `DemoFixtures`
(the fixtures, one copy, under `assets/`), `DemoDevice` (the machine a
report was made on), `DemoReport` and `DemoCheckResult` (a check's figures
and missed bounds, as text and JSON), and `DemoCheckPage` (runs a check,
shows its progress and its report to copy).

## The fixtures

| Folder | What |
| --- | --- |
| `assets/speech/` | FLEURS recordings with their transcripts, 16 kHz mono (CC-BY-4.0) |
| `assets/analysis/` | the analysis fixtures with their reference figures |
| `assets/extract/` | videos in four containers and two recordings; `README.md` says what each frame shows |
| `assets/chain/` | the sample video of the whole chain with its transcript |

An application that takes the kit bundles them (about 30 MB).

## License

BSD 3-Clause. See [LICENSE](LICENSE).
