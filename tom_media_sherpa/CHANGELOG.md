# Changelog

## 0.3.1

- `lib/` formatted with the Dart 3.14 formatter (pub.dev's static-analysis points).

## 0.3.0

- Flutter 3.50 and Dart 3.14: the floors are `sdk: ^3.14.0` and `flutter: ">=3.50.0"`.

## Unreleased

In the browser, an error of the engine carries the last lines sherpa-onnx
printed before it, which say why a model did not load.

## 0.2.0

Sound events: `SherpaEngine.openTagger` with `SherpaTagger` over CED (the
isolate's backend), `tagsSoundEvents` false in the browser with
`sherpaNoTaggingInBrowser` as the reason; `FakeSherpaEngine` tags too.

## 0.1.0

The sherpa-onnx engine for the Tom media packages: `SherpaEngine` started
once and run in an isolate (macOS, Windows, Linux, iOS, Android) or a Web
Worker (browser, with the repairs of `sherpa_onnx` 2.0.3's web half),
recognizers, Silero VAD and speaker separation opened from model paths,
`SpeechStretcher` with `LevelEvener` and 0.25 s margins, the `sileroVad`
catalogue entry, and `FakeSherpaEngine` in `testing.dart`.
