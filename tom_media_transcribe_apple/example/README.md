# tom_media_transcribe_apple example

Transcripts with Apple's Speech framework on the device: a screen that
transcribes a speech fixture with the recognizer of its language and shows
its word error rate, and a check of every fixture. The screen and the
check are `tom_media_demo_kit`'s (`transcribe.dart`); the example gives
them Apple's recognizer and its bounds (`lib/main.dart`).

```sh
flutter build macos --dart-define=CHECK=true
open build/macos/Build/Products/Release/tom_media_transcribe_apple_example.app
```

macOS asks for the Speech Recognition permission only of an application
started as one (`open`, the Finder), and needs Dictation on in System
Settings. The check writes its report to `apple_check.json` in the
application's support folder
(`~/Library/Containers/dev.tom.media.tomMediaTranscribeAppleExample/Data/Library/Application Support/dev.tom.media.tomMediaTranscribeAppleExample/`)
and holds each word error rate to its bound, the measured value plus three
points.

The fixtures (`tom_media_demo_kit/assets/speech/`) are FLEURS recordings
(Google, CC-BY-4.0: Conneau et al., "FLEURS: Few-shot Learning Evaluation
of Universal Representations of Speech", 2022, `google/fleurs` on Hugging
Face), 16 kHz mono, each beside its reference text: English and German, clean,
with pink noise at 5 dB SNR, and two speakers taking turns. The recordings
were cut, levelled, joined and mixed; the sentences and the voices are
FLEURS's.

The package on pub.dev leaves these recordings out to stay small; the example runs from the repository, [al-the-bear/tom_modules_media](https://github.com/al-the-bear/tom_modules_media).
