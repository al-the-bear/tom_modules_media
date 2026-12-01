# Transcripts with Android's speech recognizer

How `AndroidTranscriber` uses the system's recognizer, and when it refuses.

## When it can be used

`capabilities()` and every transcript check, in this order:

| Situation | Answer |
| --- | --- |
| not Android | unavailable |
| Android older than 13 (a file as the source needs 13) | unavailable |
| no on-device recognizer | unavailable: the network service is not used |
| the locale's on-device pack not installed, but supported | unavailable: it can be downloaded in the system's settings |
| the locale not supported on the device | unavailable, `unsupported` |
| the recognizer reports an error when asked what it supports | unavailable, with the system's error |
| the recognizer does not answer within 30 s what it supports | unavailable: the pack cannot be confirmed |
| otherwise | available |

The check is `SpeechRecognizer.checkRecognitionSupport` on the on-device
recognizer: a locale counts as installed when its tag, or its language,
is among `installedOnDeviceLanguages`.

## How a transcript is made

1. `transcribe(sound)` opens a temporary file in the application's cache
   (`begin`) and writes every chunk to it as 16-bit samples (`append`).
2. When the sound has ended (`finish`), the support is checked again; a
   refusal deletes the file and throws the typed `MediaException` with the
   reason.
3. The on-device recognizer gets the file as `EXTRA_AUDIO_SOURCE` (16 kHz,
   mono, 16 bit) in a segmented session, with `EXTRA_PREFER_OFFLINE`, and
   reports text per utterance until the session ends.
4. The utterances become one segment over the whole sound, the recognizer
   giving no times. A file without speech (no match, speech timeout) is an
   empty transcript; any other error is passed on by its name, e.g.
   `client error (5)`, `language not available (13)`.
5. The file is deleted when the recognition ends; a recognition that does
   not answer within ten minutes fails.

Cancelling stops the recognizer (`abort`), and `transcribe` throws
`TomOperationCancelled`.

## The description

| | |
| --- | --- |
| `engine` | `Android SpeechRecognizer (<locale>)` |
| `inputFormat` | 16 kHz mono |
| `languages` | the transcriber's locale |
| `detectsLanguage`, `wordTimes`, `confidence` | no |
| `sendsAudio` | no |

## Measured

The Android emulator (Pixel 3a image, Android 13, one virtual CPU): its
on-device recognizer (`com.google.android.as`) answers what it supports
only after more than ten seconds. English is installed: the capability is
available, and the recognition of a file then fails with the system's
`client error (5)`. German is supported but not installed: it is refused
with that reason before any sound is handed over. A real phone with
Google's on-device packs is the case left to try by hand.
