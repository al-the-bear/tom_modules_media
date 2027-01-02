# tom_media_analysis_sherpa example

Audio analysis with `tom_media_analysis_dart` and `tom_media_analysis_sherpa`:
a screen where a fixture is chosen and analysed — its loudness, the waveform
with the speech stretches and the speakers marked under it, the spectrogram
and the sound events — and a check of every fixture. The models are fetched
once and stay in the store.

The screen, the check and the fixtures are `tom_media_demo_kit`'s
(`package:tom_media_demo_kit/analysis.dart`), shared with the demo
application; this example only opens sherpa-onnx's analyzers for them
(`lib/models.dart`) and the platform's decoders.

```sh
flutter run -d macos                             # the screen
flutter test integration_test -d macos           # the check as a test
flutter run -d chrome --dart-define=CHECK=true --dart-define=MIRROR=http://localhost:8765/
```

The check prints `ANALYSIS_LOG` per fixture, `ANALYSIS_CHECK <key> {json}`
per result and `ANALYSIS_CHECK_FAILURES [...]` last. Its `--dart-define`s:

| Define | Does |
| --- | --- |
| `CHECK=true` | runs the check instead of the screen |
| `MIRROR=<url>` | fetches the models from a mirror holding sherpa-onnx's release files (a browser needs one that sends CORS headers; GitHub's release downloads send none) |
| `TRANSCRIPT=true` | also joins a transcript (Whisper base) with the speakers |
| `THREADS=<n>` | the threads the models compute with (default 2) |

## What the check holds

Every fixture goes through every kind of analysis, read by the platform's
own decoders (`tom_media_extract_platform`), each result held to the bound
the design measured (§7 of [media_measurements.md](../../doc/media_measurements.md)):

- **Loudness** by `tom_media_analysis_dart` within 0.4 LU (integrated and
  largest short-term) and 0.5 LU (range) of FFmpeg's references, the tones
  at −23.0 LUFS within 0.1; the stereo fixtures measured in stereo.
- **Speech stretches** by F1 over 10 ms frames, each fixture's bound the
  design's measurement less 0.03, and nothing in the music.
- **Who speaks when** by diarization error rate (no collar), each fixture's
  bound the measurement plus 3 points; told the number of speakers,
  `en_dialogue` finds exactly two.
- **Sound events:** the obvious class first (Speech, Music, Sine wave),
  unavailable in the browser with the reason.
- **With a transcript** (`TRANSCRIPT=true`): Whisper base's segments joined
  with the turns, the share carrying the marked speaker.

The measures are `tom_media_model`'s `spanAgreement` and `diarizationError`.

## The fixtures

`assets/analysis/` of `tom_media_demo_kit`, each FLAC beside a JSON with
its references (FFmpeg's loudness, the marked speech stretches and
sentences with their speakers):

- **Speech:** FLEURS recordings (Google, CC-BY-4.0: Conneau et al.,
  "FLEURS: Few-shot Learning Evaluation of Universal Representations of
  Speech", 2022, `google/fleurs` on Hugging Face) in English and German,
  clean, with pink noise and with two speakers; `en_dialogue` from
  LibriSpeech (CC-BY-4.0). Cut, levelled and joined; the sentences and the
  voices are theirs.
- **Music and tones:** generated.
- **Stereo:** `stereo_split` (speech left, music right) and `stereo_tone`,
  written by `buildkit -p MEDKIT :pipeline stereo-fixtures` (a D4rt step of
  tom_media_demo_kit, `tool/steps/stereo_fixtures.dart`; needs ffmpeg).

The mono fixtures were written by the media probe's fixture scripts,
archived with the probe in `tom_archived` (`code/261207_tom-media-probe/`).

The package on pub.dev leaves these recordings out to stay small; the example runs from the repository, [al-the-bear/tom_modules_media](https://github.com/al-the-bear/tom_modules_media).

## License

BSD 3-Clause, like the package.
