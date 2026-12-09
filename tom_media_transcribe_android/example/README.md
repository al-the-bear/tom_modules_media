# tom_media_transcribe_android example

Whether Android's on-device recognizer takes English and German on this
device, and a transcript of an English fixture where it does:

```sh
flutter run -d <device> --dart-define=CHECK=true   # prints ANDROID_CHECK {json}
```

Where a language's on-device pack is not installed, the capability says so
and a transcript is refused with the same reason; the network service is
never used. The screen and the check are `tom_media_demo_kit`'s
(`transcribe.dart`); the example gives them Android's recognizer
(`lib/main.dart`).

The fixture (`tom_media_demo_kit/assets/speech/en_clean.wav`) is made of
FLEURS recordings (Google, CC-BY-4.0: Conneau et al., "FLEURS: Few-shot
Learning Evaluation of Universal Representations of Speech", 2022,
`google/fleurs` on Hugging Face), cut, levelled and joined; the sentences
and the voices are FLEURS's.

The package on pub.dev leaves these recordings out to stay small; the example runs from the repository, [al-the-bear/tom_modules_media](https://github.com/al-the-bear/tom_modules_media).
