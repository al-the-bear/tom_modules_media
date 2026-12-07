# The sherpa-onnx engine

How `tom_media_sherpa` runs sherpa-onnx for the media packages, and what
its speech stretches are.

## Where the engine runs

sherpa-onnx's calls block: loading Parakeet takes 1.5 s, a minute of speech
takes seconds of work. The engine therefore runs where it blocks nothing:

| Platform | Where | Threads |
| --- | --- | --- |
| macOS, Windows, Linux, iOS, Android | an isolate of its own, which loads the native library and holds every model | as asked (`SherpaEngine.start(threads:)`, default 2) |
| Browser | a Web Worker started from a Blob URL, which loads the WebAssembly build of `sherpa_onnx_web` | one |

The package is a Dart-only Flutter plugin: Flutter registers the isolate
engine on the five native platforms and the worker engine in the browser
(`SherpaEngine.starter`), so neither half is imported by an application,
and a browser build reaches no `dart:io`. `SherpaEngine.start()` answers
one engine until it is disposed. Outside a Flutter application (a host
test, a Dart program) `startIsolateEngine(library:)` in
`src/io/io_plugin.dart` takes the folder of the native library.

## One protocol, two backends

The isolate and the worker serve the same requests, `{id, op, args}` in and
`{id, ok, result | error}` out, one after the other:

| Request | Arguments | Answer |
| --- | --- | --- |
| `openRecognizer` | handle, model (kind, encoder, decoder, joiner, tokens, language), threads | – |
| `recognize` | handle, 16 kHz mono samples | text, tokens, their times in seconds, language |
| `setLanguage` | handle, model with the new language | – |
| `openDetector` | handle, model path, threshold, minSilence, minSpeech, maxSpeech | – |
| `accept` | handle, samples | the stretches that ended, as start and length in samples |
| `flush` | handle | the stretches still open |
| `openDiarizer` | handle, segmentation and embedding model paths, threads, speakers (−1: found), threshold, minSpeech, minSilence | – |
| `diarize` | handle, the whole sound's samples | the turns, as start, end (seconds) and speaker |
| `openTagger` | handle, CED model path, labels path, threads (not served by the worker) | – |
| `tag` | handle, at most ten seconds of samples, top | the events, as name and probability, the most likely first |
| `close` | handle | – |

`SherpaChannelEngine` is the client both share; a failure inside the
engine becomes a `MediaFailed` naming the request.

### Model files in the browser

A path beginning `opfs:` (as `tom_media_model_store`'s browser store gives
it) is read from the origin-private file system by the worker; any other
path is fetched as a URL. The worker writes the files into the engine's
in-memory file system, loads the model and removes the files again, so a
model is held in the tab's memory once.

## Speech stretches

`SpeechStretcher.stretches(sound)` reads 16 kHz mono chunks and answers the
stretches of speech as they end:

1. The level is evened (below) on a copy, which only the detector sees.
2. Silero VAD takes windows of 512 samples (a remainder waits for the next
   chunk) and reports a stretch once 0.4 s of silence ends it, or at 25 s.
3. Each stretch is widened by 0.25 s on both sides: the detector reports
   speech a little late and stops a little early, and the margin keeps the
   first and last syllables.
4. The stretch carries the original samples, its start and its end.

Sound no stretch can still need is dropped as it goes, so an hour of sound
holds at most the longest stretch and its margins in memory.

## Level evening

FLEURS's recordings differ by more than 20 dB from one sentence to the
next; with sentences of such levels joined, Silero VAD misses the quiet
ones. Measured with Whisper base on two English speakers with every other
sentence 25 dB quieter: 27.6 % word error rate without evening, 15.5 %
with it; with Parakeet 52.6 % and 19.0 %, as for the sentences at one
level.

`LevelEvener`:

- measures the level over a quarter second, in windows of 32 ms;
- counts only speech: sound above −60 dBFS and 6 dB above the noise between
  words (the quietest 32 ms of the last two seconds), so a pause in noisy
  sound never raises the noise towards the speech;
- follows the speech level, rising in about 0.2 s and falling in about
  0.4 s;
- raises speech more than 12 dB below −20 dBFS to that band's edge, by at
  most 30 dB, the gain changing linearly over each window; speech within
  the band, or louder, is left exactly as it is (`maxCut` lowers loud
  speech where an application wants that).

Leaving well-levelled and loud speech alone matters: every change of gain
moves where the detector says a stretch begins and ends, and the
recognizer's text moves with it. With a band of 6 dB, noisy German at about
−27 dBFS was raised by 2 dB and Parakeet's word error rate moved from
19.2 % to 20.5 %; with 12 dB it is left as it is, and every levelled
fixture gives the same stretches as without evening.

## The browser's repairs

Three faults of `sherpa_onnx` 2.0.3's web half, repaired in the worker until
upstream makes them:

1. Its loader evaluates the JS wrappers with an indirect `eval`, where a
   `class` declaration stays in that evaluation's scope; the Dart side then
   finds no `OfflineRecognizer`. The worker evaluates each wrapper with
   every top-level `class X` written as `globalThis.X = class X`.
2. It passes a `Float32List` view to the engine as its whole underlying
   buffer. The engine's samples always cross as their own `Float32Array`.

3. It refuses speaker separation (`OfflineSpeakerDiarization`) on the web,
   though the WebAssembly build holds it and the wrapper
   `sherpa-onnx-speaker-diarization.js` wraps it. The worker uses the
   wrapper's class (made global by the first repair) for `openDiarizer`
   and `diarize`, for `tom_media_analysis_sherpa`.
