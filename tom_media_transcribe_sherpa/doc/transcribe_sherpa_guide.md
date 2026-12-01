# Transcripts with sherpa-onnx

How `SherpaTranscriber` turns sound into a transcript, what each model
gives, and how the example application checks it.

## The models

`SherpaSpeechModels` holds the catalogue entries; `tom_media_model_store`
fetches them from sherpa-onnx's `asr-models` release (or an application's
mirror) and keeps only the files the engine opens:

| Entry | Release file | Kept | Languages |
| --- | --- | --- | --- |
| `parakeetV3` | `sherpa-onnx-nemo-parakeet-tdt-0.6b-v3-int8.tar.bz2`, 487 MB | encoder, decoder, joiner (int8), tokens: 671 MB | bg, hr, cs, da, nl, en, et, fi, fr, de, el, hu, it, lv, lt, mt, pl, pt, ro, sk, sl, es, sv, ru, uk |
| `whisperBase` | `sherpa-onnx-whisper-base.tar.bz2`, 208 MB | encoder, decoder (int8), tokens: 161 MB | 99, detected |
| `whisperSmall` | `sherpa-onnx-whisper-small.tar.bz2`, 639 MB | encoder, decoder (int8), tokens: 375 MB | 99, detected |

Each archive, and each file kept from it, carries its size and SHA-256;
the store checks every file before it can be opened. The voice detector's
model, `sileroVad`, is `tom_media_sherpa`'s. `recognizerOf(local)` gives
the files' paths as the engine opens them.

## How a transcript is made

1. `SherpaTranscriber(model, vad: vad)` loads nothing; `capabilities()`
   starts the engine and loads the model, and says why when it cannot;
   `SherpaTranscriber.open` does it at once.
2. `transcribe(sound)` takes 16 kHz mono chunks. A Silero VAD detector is
   opened for the call; the level is evened for it, and the sound is cut
   into stretches of speech of at most 25 s, each widened by 0.25 s
   (`tom_media_sherpa`'s `SpeechStretcher`).
3. Each stretch is recognized as it ends, while the sound still streams in;
   only the longest stretch and its margins are held.
4. A stretch becomes a segment: its start and end, the text, and for
   Parakeet its words, each starting at its first token's time and ending
   where the next begins. A stretch whose text is empty or a Whisper label
   for sound without words is dropped.
5. `onProgress` is told the sound read and the segments made after each
   stretch; `cancel` stops between chunks and between stretches.

Calls on one transcriber run one after the other; the engine is shared by
every transcriber of the application.

## Languages

- **Whisper** detects the language when `transcribe` is given none, and the
  transcript says which (`language`, e.g. `de`). Given a language, Whisper
  is told it: `de-AT` tells it `de`. Whisper base detects German in heavy
  noise as French; tell it the language where it is known.
- **Parakeet** transcribes its 25 languages and reports none; the
  transcript carries the language given, or none. A language outside its
  list is refused with `MediaUnsupported` before any sound is read.

`description.understands(tag)` answers whether a language is taken.

## What the engines give

| | Whisper | Parakeet |
| --- | --- | --- |
| `detectsLanguage` | yes | no |
| `wordTimes` | no: the release's exports lack the attention outputs | yes, each word's start (its end is the next word's start) |
| `confidence` | no | no |
| `sendsAudio` | no | no |

## The check

The example application runs every speech fixture through every model it is
given and holds each word error rate to a bound, the highest value measured
for that model and fixture on six platforms plus three points:

| Fixture | Whisper base | Whisper small | Parakeet v3 |
| --- | --- | --- | --- |
| `en_clean` | 9 % | 8 % | 7 % |
| `en_noisy` (5 dB SNR) | 14 % | 7 % | 10 % |
| `en_two` (two speakers) | 17 % | 12 % | 22 % |
| `en_uneven` (every other sentence 25 dB quieter) | 17 % | 12 % | 22 % |
| `de_clean` | 33 % | 14 % | 13 % |
| `de_noisy` | 99 % | 30 % | 24 % |
| `de_two` | 24 % | 19 % | 13 % |

The references are FLEURS's own transcriptions, which write numbers as
digits; an engine writing a number in words is counted wrong, which is most
of Parakeet's errors in `en_two`. Run it with
`flutter test integration_test -d <device> --dart-define=MODELS=...` or,
in a browser, `flutter run -d chrome --dart-define=CHECK=true
--dart-define=MIRROR=<url>`; the example's README says more.
