# Media measurements

The figures the media packages are built on: what the recorders, the
extraction, the transcript engines and the analyses gave on the six
platforms, measured with the prototypes before the packages were written.
The transcriber bounds of `tom_media_demo_kit` (`measuredWerBounds`), the
speaker agreement of `tom_media_model` and the checks of the demo kit take
their values from here; when a measurement is redone, this document changes
with them.

The prototypes are archived in the `tom_archived` repository
(`code/261207_tom-media-probe`, with their code and fixtures).

## 1. The machines

| Platform | Machine | Microphone | Camera |
| --- | --- | --- | --- |
| macOS 15.7 | mbp, release build | built-in (mono), and a virtual second device | FaceTime HD |
| Windows (build 26200) | legiondary01 over SSH, release build | Realtek microphone array, delivering silence | integrated camera |
| Linux (Ubuntu 24.04) | bigbeast over SSH on its xrdp display, release build | two virtual PulseAudio sources, delivering silence | **none** |
| iOS 18.6 | simulator on mbp, debug build | the Mac's microphone | **none** (the simulator has no camera) |
| Android 13 | emulator on mbp (Pixel 3a), release build | the emulator's virtual microphone | the emulator's back and front cameras (a virtual scene) |
| Web | Chrome 158 on mbp, debug build | Chrome's fake devices (a beep) | Chrome's fake camera |

Recording and extraction were measured on 2026-11-25, transcripts on
2026-11-30. File sizes of compressed formats depend on what is recorded:
where the source was silence or a test tone the size is given in brackets
and says nothing about speech.

## 2. Recording video with sound

| | Candidate | Init (ms) | Start (ms) | Stop (ms) | MB per minute with the `high` preset | File |
| --- | --- | --- | --- | --- | --- | --- |
| macOS | `camera_desktop` 2.0.0 | 1,490–1,560; **5,860 the first time** | 123–267 | 11–27 | 45–47 | MP4: H.264 High, 1280×720, 30 fps, 6.2 Mbit/s; AAC-LC stereo 44.1 kHz |
| macOS | `camera_macos` 0.1.1 | 305–330 | 16–18 | 16–28 | 55 | MP4: H.264 Main, 1280×720, 30 fps; AAC-LC stereo 48 kHz. **Failed in one of three runs** (`ASSET_WRITER_FAIL`, AVAssetWriter error -12785, no file) |
| Windows | `camera_desktop` 2.0.0 | 271 | 540 | 106 | 17 | MP4: H.264 Main, 1280×720, 2.4 Mbit/s; AAC-LC mono 44.1 kHz |
| Windows | `camera_windows` 0.3.1 | 1,004 | 603 | 55 | 56 | MP4: H.264 Main, **1920×1080** for the same `high` preset, 7.4 Mbit/s; AAC-LC mono 44.1 kHz |
| Linux | `camera_desktop` (GStreamer) | builds; **not recorded: no camera** | | | | |
| iOS | `camera` 0.12.2 | **not recorded: the simulator lists no camera** | | | | |
| Android emulator | `camera` (CameraX) | 93–104 | 986–997 | 324–1,062 | [4–7] | MP4 |
| Chrome | `camera` (`camera_web`) | 134 | 1 | 2 | [5.4] | WebM: VP9 with Opus (`video/webm;codecs="vp9,opus"`) |

- **One API is enough.** `camera`'s `CameraController` and `CameraPreview`
  drive iOS, Android and the web, and with `camera_desktop` also macOS,
  Windows and Linux. The probe's video code has no platform branch.
- **`camera_desktop` and `camera_windows` cannot be in one build.** Both
  register as the Windows implementation of `camera`, and `flutter pub get`
  refuses the pair. `camera_windows` was measured in a second build with the
  dependency swapped. A library chooses one for all three desktops or
  carries a Windows-only package.
- **`camera_macos` is out.** It is faster to start, but it has its own API
  (a view widget that hands out a controller), it failed one run in three,
  and `camera_desktop` covers macOS behind the common API.
- **The first camera start on macOS takes six seconds** with
  `camera_desktop` (1.5 s afterwards). A library shows a waiting state.
- **The same preset is not the same picture.** With `ResolutionPreset.high`
  `camera_windows` records 1920×1080 where `camera_desktop` and the phones
  record 1280×720. A library names sizes, not presets.
- **The web records WebM**, not MP4, and hands back a blob URL instead of a
  file. What follows a recording (extraction, transcript) has to take both.
- **A camera records while it starts and stops.** Three seconds recorded on
  the Android emulator came out as 3.7 to 4.4 seconds in the file (4.0 s of
  sound, the picture longer still at seven frames from the starved virtual
  camera): CameraX's start and stop of up to a second each are inside the
  recording. The recording's duration is read from the file.

## 3. What each platform opens

Four fixtures of ten seconds (MP4 with H.264 and AAC, MOV with HEVC and
AAC, WebM with VP9 and Opus, MKV with H.264 and AAC) and a video recorded by
the prototype just before.

| | macOS | iOS simulator | Android emulator | Windows | Linux (bigbeast) | Chrome |
| --- | --- | --- | --- | --- | --- | --- |
| MP4, H.264, AAC | yes | yes | yes | yes | only with two more plugin packages | yes |
| MOV, HEVC, AAC | yes | yes | yes | yes (this machine has the HEVC decoder) | only with two more plugin packages | yes |
| WebM, VP9, Opus | **no** | **no** | yes | yes | yes | yes |
| MKV, H.264, AAC | **no** | **no** | yes | yes | only with two more plugin packages | yes |
| The video the probe recorded | yes (MP4, H.264, AAC) | no camera | yes (MP4, H.264, AMR sound at 8 kHz from the emulator) | yes (MP4, H.264, AAC) | no camera | yes (WebM blob) |

- **Apple opens no WebM and no MKV.** AVFoundation finds no track in
  either. What an Apple device records and what a phone sends (MP4, MOV)
  opens; a WebM recorded in a browser does not.
- **Linux opens what its GStreamer plugins cover.** With `plugins-base` and
  `plugins-good`, which bigbeast has, only the WebM opened; for the others
  GStreamer answered "your installation is missing a plug-in" and named the
  decoders (H.264, H.265, AAC). They opened once two more plugins were
  there: `libgstlibav.so` from `gstreamer1.0-libav` (the decoders, over the
  FFmpeg libraries the machine already has) and `libgstvideoparsersbad.so`
  from `gstreamer1.0-plugins-bad` (the H.264 and H.265 parsers). Both were
  taken from the distribution's packages into a scratch folder and named in
  `GST_PLUGIN_PATH`; nothing was installed. The library names the two
  packages as requirements and passes GStreamer's sentence on when one is
  missing.
- **Linux decodes video without anything under GPL in our code,** and
  without anything bundled: the probe links only GStreamer's own libraries
  (LGPL, installed). What the decoder plugin behind it is, the machine
  decides.

## 4. Transcript fixtures

Six recordings of read speech of 42 to 62 s from FLEURS (Google, CC-BY-4.0),
and one video (in the archived prototype's `assets/speech/`, with their
source, licence and reference texts; `tom_media_demo_kit/assets/speech/`
carries the ones the demo kit's checks run):

| Fixture | What |
| --- | --- |
| `en_clean`, `de_clean` | five sentences, five women reading, one after the other |
| `en_noisy`, `de_noisy` | the same with pink noise at 5 dB SNR |
| `en_two`, `de_two` | six sentences, a man and a woman taking turns |
| `en_clean.mp4` | `en_clean`'s sound in an MP4 video (AAC 64 kbit/s), transcribed through extraction |

The reference text of each sentence is FLEURS's own human transcription;
it was not checked again by ear here. It writes numbers as digits
(`11:00 Uhr`, `8%`) and once holds words nobody reads (`(UTC +1)`), so an
engine writing numbers in words is counted wrong: those are about half of
Parakeet's errors in `en_two` and some of every engine's in German. The
word error rate (WER) compares lower-case words without punctuation.

Measured on 2026-11-30 on the machines of §1 (macOS on mbp with Apple's
recognizer allowed and Dictation switched on; legiondary01 and bigbeast
over SSH; the iOS simulator and the Android emulator, a Pixel 3a image
with **one** virtual CPU and 4 GB; Chrome 158), four threads where the
platform gives them, one in the browser. The raw reports are kept with the design record in the
Webwork quest.

## 5. Transcript accuracy (word error rate)

The same model gives nearly the same text on every platform (it runs the
same ONNX graph); the table gives the range over the six platforms, Whisper
small over the three desktops.

| Fixture | whisper-tiny | whisper-base | whisper-small | parakeet-v3 | Apple (macOS) |
| --- | --- | --- | --- | --- | --- |
| en_clean | 17–18 % | 4–6 % | 3–5 % | 3–4 % | 11 % |
| en_noisy | 25–31 % | 9–11 % | 4 % | 4–7 % | 28 % |
| en_two | 17–22 % | 14 % | 8–9 % | 16–19 % (numbers in words) | 18 % |
| de_clean | 36–41 % | 22–30 % | 11 % | 10 % | 14 % |
| de_noisy | 95–108 % | 78–96 %, detected as French | 22–27 % | 19–21 % | 30 % |
| de_two | 31–35 % | 16–21 % | 14–16 % | 8–10 % | 41 % |
| en_clean.mp4 | 14–17 % | 6 % | 4–5 % | 3–4 % | – |

- **Parakeet v3 is the most accurate model that a phone can still carry**,
  and clearly the best in German. Whisper small matches it in English and
  is a little behind in German, at a third of Parakeet's speed.
- **Whisper tiny is not usable for German** and weak for English; Whisper
  base is good in clean English and falls apart in German noise, where it
  even detects the wrong language.
- **Apple's on-device recognizer** lies between Whisper tiny and base in
  English, is better than base in clean German, and drops words in noise and at the start of
  each utterance (`de_two` 41 %).
- **Through a video** the transcript is as good as from the file: AAC at
  64 kbit/s costs nothing measurable.

## 6. Analysis fixtures

The seven speech fixtures of §4 and five more, made with the prototype's
`tool/make_analysis_fixtures.py` (the prototype is archived in the
`tom_archived` repository, `code/261207_tom-media-probe`, with its fixtures,
sources and licences; `tom_media_demo_kit/assets/analysis/` carries the
ones the demo kit's checks run):

| Fixture | What | Reference |
| --- | --- | --- |
| `en_dialogue` | eight sentences of two LibriSpeech speakers (CC-BY-4.0) taking turns, 55.8 s | who speaks each sentence |
| `m090_a_minor`, `m120_c_major`, `m140_e_major` | 30 s of generated music: drums, a bass on every beat, chords, a melody | the tempo and key they were made with |
| `tone_1k` | a 1 kHz sine at -20 dBFS, 20 s, as EBU Tech 3341 checks a meter | -23.0 LUFS |
| an hour | `tool/make_fixtures.sh long`: a generated MP4 video (H.264, AAC), 60 min, its sound a 440 Hz tone | – |

- **Loudness references:** FFmpeg's `ebur128` filter over each file
  decoded to mono at 48 kHz, as the probe reads it (FFmpeg is the reference
  meter on the machine that made the fixtures; nothing of it is shipped).
- **Speech marks:** where the clean sound lies above -45 dBFS in 10 ms
  frames, short gaps closed; the noisy fixtures carry the marks of their
  clean counterpart.
- **Speakers:** each FLEURS sentence is read by someone else (§4: the
  "two-speaker" fixtures hold six voices, the clean ones five), so every
  sentence is marked with its own recording as its voice; only
  `en_dialogue` holds two voices that return.

## 7. Analysis correctness

The same code gives the same results on all six platforms: the pure Dart
because it is Dart, the models because sherpa-onnx runs the same graphs.
The ranges are over the six platforms.

| Analysis | Result |
| --- | --- |
| Integrated loudness | within 0.4 LU of FFmpeg on every fixture and platform (the tone exact at -23.0 LUFS); 0.1–0.2 LU low on macOS, Linux, iOS and Chrome, up to 0.4 LU low on Windows and Android, where the plugin resamples with its own linear converter |
| Largest short-term loudness | within 0.4 LU |
| Loudness range | within 0.5 LU (`de_clean`: 10.0–10.1 against 10.5) |
| Sample peak | up to 1.4 dB off: every platform resamples the sound to 48 kHz, and resampling moves the peaks (`en_two` 1.4 dB high on Linux, the music up to 1.3 dB low). A true peak (4× oversampling) does not depend on it; it is not computed |
| Speech stretches (Silero VAD) | F1 0.92–0.98 over 10 ms frames, mean 0.95; precision 0.89–1.0, recall 0.86–1.0; the noisy fixtures as good as the clean ones; nothing found in the music |
| Who speaks when | diarization error rate (no collar) 19.8 % (`en_two`), 30.4 % (`en_dialogue`), 41.6–51 % on the fixtures of five or six women; equal on every platform within 1.2 points |
| Speaker turns joined with the transcript | 32 of 48 transcript segments carry the right speaker (67 %), `en_dialogue` 10 of 13 |
| Tempo | 120 and 140 BPM right (119.8 and 140.3); 90 BPM read as **180.6** (double) |
| Key | C major right; A minor read as C major and E major as C# minor: each its relative key (same notes) |
| Sound events (CED mini) | the obvious class first every time: Speech 0.69–0.92, Music 0.87–0.89, Sine wave 0.62–0.66, Pink noise 0.64–0.70 where noise was mixed in; then plausible neighbours (Conversation, Narration, Drum machine) and some noise ("Door", "Spray", "Clicking" for clean speech) |

- **Who speaks when undercounts similar voices.** On the FLEURS fixtures
  (five or six women reading one after the other) the clustering found two
  or three speakers; on `en_two` (men and women alternating) five of six.
  On `en_dialogue` it found three for two: speaker 1272's utterances come
  from two chapters recorded apart, and the second chapter became a third
  speaker. The threshold (0.5) is the one setting; sherpa-onnx also takes
  the number of speakers when it is known, which a recording of a known
  meeting has. The joined transcript reads as expected:

  ```text
  S1: He was in a fevered state of mind, owing to the blight his wife's
      action threatened to cast upon his entire future.
  S0: Only unfortunately his own work never does get good.
  S1: He would have to pay her the money which she would now regularly
      demand or there would be trouble.
  ```

- **Tempo and key are the textbook weaknesses** of an autocorrelation and
  a chroma profile: tempo octave errors (90 read as 180) and relative keys
  (same notes, different tonic). Both always answer: the speech fixtures
  get a tempo and "F# major", the sine a tempo of 125 and B major. A
  library needs a confidence (the profile correlation is reported, 0.6–0.7
  on music) and a rule for "no tempo, no key".
- **The figures need the whole sound:** the first runs on macOS analysed
  39.5 of 41.9 s and Windows 41.0 s, because the end of the sound was lost
  between chunks; the figures above are from the runs after that was fixed.
- **The fixtures are mono.** The probe measures the mono mix; EBU R128
  weights and sums the channels of a stereo file, so a library measures
  each channel before mixing down (and the platforms mix down differently).
