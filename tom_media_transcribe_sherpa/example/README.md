# tom_media_transcribe_sherpa example

Transcripts with `tom_media_transcribe_sherpa`: a screen that fetches a
model into the platform's store, transcribes a speech fixture and shows it
in `MediaTranscriptView`, with the models' licences; and a check of every
fixture through every model chosen. The screen and the check are
`tom_media_demo_kit`'s (`transcribe.dart`); the example makes the sherpa
transcribers they run (`lib/sherpa_transcribers.dart`).

```sh
flutter run -d macos                                       # the screen
flutter test integration_test -d macos \
  --dart-define=MODELS=whisper-base,whisper-small,parakeet-v3   # the check as a test
flutter run -d chrome --dart-define=CHECK=true \
  --dart-define=MIRROR=http://localhost:8765/               # the check in a browser
```

The check prints `TRANSCRIPT_LOG <model> <fixture> {...}` per transcript
and `TRANSCRIPT_CHECK <model> {json}` per model: the word error rate and its
bound, the work per second of sound, segments, word times, the language.
`MODELS` defaults to `whisper-base,parakeet-v3`; `THREADS` (default 4)
sets the threads a model computes with. `SPEAKERS=true` also
separates the speakers of `en_two` with `tom_media_sherpa`'s speaker
separation (pyannote segmentation 3.0, MIT, and 3D-Speaker CAM++,
Apache-2.0, fetched like the speech models) and prints
`TRANSCRIPT_CHECK speakers {...}`.

The models come from sherpa-onnx's release unless `MIRROR` names another
base URL holding the same files (`silero_vad.onnx` and the `.tar.bz2`
archives). A browser needs such a mirror: GitHub's release downloads send
no CORS headers. The Android emulator reaches the host as `10.0.2.2`.

The fixtures (`tom_media_demo_kit/assets/speech/`) are FLEURS recordings
(Google, CC-BY-4.0: Conneau et al., "FLEURS: Few-shot Learning Evaluation
of Universal Representations of Speech", 2022, `google/fleurs` on Hugging
Face), 16 kHz mono, each beside its reference text: English and German, clean,
with pink noise at 5 dB SNR, and two speakers taking turns. `en_uneven` is
`en_two` with every other sentence 25 dB quieter. The recordings were cut,
levelled, joined and mixed by the media probe's fixture script (archived
with the probe in `tom_archived`, `code/261207_tom-media-probe/`); the
sentences and the voices are FLEURS's.

The package on pub.dev leaves these recordings out to stay small; the example runs from the repository, [al-the-bear/tom_modules_media](https://github.com/al-the-bear/tom_modules_media).
