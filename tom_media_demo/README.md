# Tom Media Demo

> **Attribution.** The Tom Framework is developed by Peter Nicolai Alexis Kyaw.
> These packages are BSD-3-Clause licensed.

Every Tom media module in one application: record sound and video,
extract a file's facts, sound and pictures, transcribe with every engine of
the platform side by side, analyse, run the whole chain, and hold every
module to its bounds. The device page's text heads every report, so a
figure is never read without the machine it was measured on. Not
published.

## The entries

| Entry | What it does |
| --- | --- |
| Device | platform, OS version, model, processors, memory and the app's version |
| Record | sound in every format the platform offers, with the level meter |
| Camera | video with sound from each camera, with its live picture |
| Extract | a fixture video's facts, sound and frames |
| Transcribe | the speech fixtures with sherpa-onnx's models and, on Apple platforms and Android, the system recognizer |
| Analyse | loudness, waveform, spectrogram, speech, speakers and sound events |
| Whole chain | record, take the sample or open a file from storage; extract, transcribe, analyse, export SRT and WebVTT; save the recording, the transcripts and the analysis to storage |
| Storage | where media is opened from and results are saved: a GitHub repository, or a folder on a desktop; the token |
| Checks | every module's check as a button, with its figures and the lines its terminal run prints; *Run every automatic check*; the results of this run; *Save the reports* to storage |
| Guided runs | the by-hand runs (`audiovideohand1`–`7` of the webwork quest), step by step |
| Report | this device's report: saved, shared, copied |

The screens and checks are `tom_media_demo_kit`'s; this application only
picks the implementations (`lib/services.dart`, `lib/platform/`) and
arranges the entries (`lib/sections.dart`).

## The checks

| Check | Lines | Holds |
| --- | --- | --- |
| Recording | `RECORD_CHECK`, `RECORD_CHECK_FAILURES` | every format the platform offers records and reads back |
| Camera | `CAMERA_CHECK`, `CAMERA_CHECK_FAILURES` | three seconds of video with sound from the default camera |
| Extraction | `EXTRACT_CHECK` per fixture, `EXTRACT_CHECK_FAILURES` | facts, sound and frames of the fixture videos |
| A long file | `EXTRACT_HOUR` | time and memory to read the whole sound of the test hour, written on the device (a 440 Hz tone; no video, as none of the modules encodes video), or of a picked file (a phone's camera video, a real hour of talk) |
| Transcription (sherpa-onnx) | `TRANSCRIPT_CHECK` per model, `TRANSCRIPT_CHECK_FAILURES` | the chosen models (whisper-base, whisper-small, parakeet-v3; each shown with its size and licence before the download) on the FLEURS fixtures, held to their word-error bounds |
| Apple's recognizer (macOS, iOS) | `APPLE_CHECK` | its word error rates per language, held to their bounds |
| Android's recognizer | `ANDROID_CHECK` | which languages it offers, and its word error rates (recorded, no bound measured yet) |
| Analysis | `ANALYSIS_CHECK` per fixture, `ANALYSIS_CHECK_FAILURES` | loudness, speech, speakers and sound events against the design's bounds |
| Whole chain | `EXAMPLE_CHECK` per step, `EXAMPLE_CHECK_FAILURES` | the sample video through every step |

The fixtures ship in `tom_media_demo_kit`; the models download from
sherpa-onnx's GitHub release the first time, their progress shown as the
check runs. The lines are written by the kit's `demoCheckLines`, the same
function the packages' examples print with.

## Guided runs and the report

Each by-hand run is a checklist of its DO steps: a step the app does opens
its check or screen; a step only the person sees (a permission dialog, an
incoming call, an unplugged headset) asks whether the recording went on,
paused or ended, whether its file plays, and what was seen. Steps done
outside the app (installing packages, `tccutil`, browser settings) say what
to do and take a note.

The check results and notes are kept on the device between starts
(`demo_session.json` in the app's support folder). The Report entry makes
the device's report as Markdown and JSON — the device page, every check
with its lines and the time it took, the guided notes, and every check line
again at the end — and saves it to the app's documents folder
(`tom_media_report_<platform>_<model>_<UTC time>Z.md` / `.json`), shares it
through the platform's share sheet, or copies it. An agent writes it into
the *Unmeasured, by hand* rows of the research document.

## Opening and saving

The Storage entry chooses the place; the Whole chain and the Checks page
use it.

| Platform | Places |
| --- | --- |
| macOS, Windows, Linux | a GitHub repository, or a folder picked with the platform's dialog |
| iPhone, iPad, Android | a GitHub repository |
| Web | the GitHub repository of the demo server that served the page (below); none on a page served by anything else |

- **GitHub.** The repository is `owner/name`, by default
  `al-the-bear/tom_tsm_demo_vault`, the Tom Secrets Manager's demo
  repository. It is **public**: everything saved there can be read by
  anyone. The token is asked for once (*Set the token*, or the first time
  GitHub is reached) and kept in the platform's secret store (the login
  keychain on macOS, the Keychain on iOS), never in a file; *Forget it*
  removes it.
- **A folder.** *Pick a folder* asks with the platform's dialog. Pick the
  folder that is to hold `tom_media_demo/`, not a folder inside it.
  - **macOS:** the app is sandboxed. It keeps a security-scoped bookmark of
    the picked folder with its settings, so the folder is listed and saved
    into after a restart too.
  - **A folder that was moved, deleted or whose permission was withdrawn:**
    the Storage page says so in red, and the folder is picked again.
  - **Windows and Linux** need no bookmark.
- **The web.** A browser holds no token. A page served by the demo server
  (`tom_media_demo_server`) opens and saves through the server's storage
  endpoints, with the server's token. The Storage page says so and asks for
  nothing.

Every save goes to `tom_media_demo/<device>/<UTC date>/<UTC time>_<name>`,
in the repository and in a folder alike; *Where things go* on the Storage
page names the folder of this device.

| What | From | Saved as |
| --- | --- | --- |
| a recording | Whole chain, after *Record* | the recording's file |
| the transcript | Whole chain, after the transcription | `<name>_transcript.txt`, `.srt`, `.vtt` |
| the analysis | Whole chain, after the analysis | `<name>_analysis.json` (signal, speech, speaker turns, sound events) |
| the reports | Checks, *Save the reports* | `report.md`, `report.json` and one `check_<id>.txt` per check run |

*From storage* in the Whole chain (and *List the media there* on the
Storage page) lists the sound and video files there (by extension) and takes the one chosen into the chain; a file from GitHub
is fetched to the device first. A file larger than the place takes is
refused with its size and the limit.

The code is `lib/storage/`, over `tom_core_storage` (`TomGitHubStorage`,
`TomLocalFileSystemStorage`) and `tom_credentials_ui` (the token dialog,
the secret store); the kit's screens see only its `DemoStorage` seam.

## Installing

The builds are the assets of the GitHub release
[`tom_media_demo-v<version>`](https://github.com/al-the-bear/tom_modules_media/releases)
of this repository; iOS is installed from a Mac (below).

| Platform | File | Install |
| --- | --- | --- |
| macOS 12 or later (Apple silicon and Intel) | `tom_media_demo-<version>-macos.zip` | Unzip it, move `tom_media_demo.app` into *Applications*, open it. It is signed with the team's Developer ID and notarised: Gatekeeper asks once whether to open an app downloaded from the Internet, nothing more. |
| Windows 10 or 11, x64 | `tom_media_demo-<version>-windows-x64.zip` | Right-click › *Extract All*, open the folder `tom_media_demo`, start `tom_media_demo.exe`. It is not code-signed: SmartScreen says *Windows protected your PC*; choose *More info* › *Run anyway* (once). Keep the folder whole: the `.exe` needs the `.dll` files and `data` beside it. |
| Linux, x64 | `tom_media_demo-<version>-linux-x64.tar.gz` | `tar -xzf tom_media_demo-<version>-linux-x64.tar.gz`, then `./tom_media_demo/tom_media_demo`. It needs the packages below. |
| Android 7 or later | `tom_media_demo-<version>-android.apk` | Open the file on the phone (or `adb install tom_media_demo-<version>-android.apk`) and allow the browser or the files app to install unknown apps when asked. One APK for every processor. It is signed with the build Mac's debug key: an APK built elsewhere has another signature, so uninstall the old app first. |
| iPhone, iPad | none: built and installed from a Mac | See below. |

**Linux packages** (Debian and Ubuntu names; a desktop has most of them):

| Package | For |
| --- | --- |
| `libgtk-3-0t64` (`libgtk-3-0`), `libgstreamer1.0-0`, `libgstreamer-plugins-base1.0-0` | starting at all: the libraries the application links |
| `gstreamer1.0-plugins-base`, `gstreamer1.0-plugins-good` | extraction (WAV, WebM, Ogg; the camera's picture) |
| `gstreamer1.0-libav`, `gstreamer1.0-plugins-bad` | MP4, MOV and MKV with H.264, HEVC or AAC: the fixtures of the extraction check and the whole chain |
| `pulseaudio-utils` and a running PulseAudio or PipeWire-Pulse server | recording sound (`parecord`, `pactl`); a desktop session runs the server |
| `ffmpeg` | recording AAC, Opus and FLAC (WAV is written without it) |

**iPhone and iPad.** The app is built on a Mac with Xcode and this
repository, signed with the team `76GL2352WM` (the Apple Developer Program
account the Tom Secrets Manager uses); Xcode makes the App ID and the team's
development profile itself. Connect the device by cable, then:

```sh
cd tom_ai/modules_media/tom_media_demo
flutter devices                        # the device's id
flutter run --release -d <device id>   # builds, installs and starts it
```

A device the team has not registered yet is registered by Xcode on the
first build (answer *Trust* on the device). On the device, *Settings ›
Privacy and Security › Developer Mode* must be on (iOS 16 and later; the
phone restarts once). The development profile lasts a year (the current
one until 2027-12-08): a free Apple ID's profile expires after seven days,
the team's does not. The certificates are the team's and serve every app;
a new app needs only its App ID and profile, which Xcode makes.

### What the app asks for

| Permission | When | Platforms |
| --- | --- | --- |
| Microphone | the first recording, and the Record check | all; on Windows *Settings › Privacy and security › Microphone › Let desktop apps access your microphone* must be on |
| Camera | the Camera page and check | all; on Windows the same switch for the camera |
| Speech recognition | Apple's recognizer (Transcribe, Apple's check) | macOS, iOS; Siri and Dictation must be on |
| Network | the models' first download from sherpa-onnx's GitHub release (about 1.3 GB for all three transcript models); opening and saving on GitHub | all |
| Files | *Pick a file* in the long-file check; *Pick a folder* on the Storage page | all; the macOS app is sandboxed and reads only what is picked; a picked folder is kept across restarts by a security-scoped bookmark |

### Where the report goes

The Report page saves `tom_media_report_<platform>_<model>_<UTC time>Z.md`
and `.json`, shares them or copies the Markdown:

| Platform | Folder |
| --- | --- |
| macOS | `~/Library/Containers/dev.tom.media.tomMediaDemo/Data/Documents/` (the app is sandboxed) |
| Windows | `Documents` in the user's folder |
| Linux | the user's documents folder (`xdg-user-dir DOCUMENTS`, usually `~/Documents`) |
| iPhone, iPad | *Files › On My iPhone › Tom Media Demo*, or Finder with the device connected |
| Android | the app's private folder, which no other app reaches: use *Share* or *Copy* |

## The automatic checks without a person

On macOS, Windows and Linux the release build itself runs the automatic
checks from a command line, writes the report and ends with exit code 0 when
every check passed, 1 when one failed:

```sh
tom_media_demo --run-checks                          # every automatic check
tom_media_demo --run-checks=extract,hour,transcript --models=whisper-base,parakeet-v3
tom_media_demo --run-checks --no-platform-recognizers --report-dir=<folder>
```

The macOS executable is `tom_media_demo.app/Contents/MacOS/tom_media_demo`;
started from a terminal, macOS asks that terminal for the microphone,
camera and speech-recognition permissions, so leave Apple's recognizer out
there (`--no-platform-recognizers`) or start it with
`open -n --stdout <file> tom_media_demo.app --args --run-checks …`, so the
app asks itself. Every line is printed (`DEMO_CHECK_START`, the check lines,
`DEMO_REPORT <path>`, `DEMO_RESULT <tag> passed|<failures>`, last
`DEMO_DONE passed|failed`; on macOS each line starts with `flutter:` and a space). The
check ids are `record`, `camera`, `extract`, `hour`, `transcript`, `apple`,
`android`, `analysis` and `chain`.

In a browser the page's address carries the same switches without the
dashes, and `save-reports` saves the run's report (Markdown, JSON and one
file per check) to the storage, which is the demo server's in a browser. A
report that cannot be saved fails the run. The lines go to the browser's
console. This is how the deployed server is checked from mbp:

```sh
"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --headless=new \
  --ignore-certificate-errors --user-data-dir=<scratch folder> --enable-logging=stderr \
  'https://10.8.0.1:47920/?run-checks=transcript,analysis&models=whisper-base&save-reports'
```

Wait for `DEMO_DONE` in the output, then end Chrome. A desktop run with
`--save-reports` saves through the Storage entry's place too.

## Building a release

The manual CI (`tom_media_build`) builds what the host it runs on can build
into `tom_media_build/release/<version>/` (gitignored), the version being
the demo's pubspec version without its build number:

| Host | `buildkit -p MEDBUILD :tool ci -- :release` makes |
| --- | --- |
| a Mac | the macOS zip, signed with the team's Developer ID Application identity, notarised with the team's `tsm-notary` profile and stapled (`buildkit :package --only macos --sign` over this package's `package: macos:`; `MEDIA_TEAM_ID` passed as `--team`, default 76GL2352WM, or `MEDIA_MACOS_SIGNING_IDENTITY` as `--identity`); the Android APK; the signed iOS build (checked, not kept) |
| Windows (from Git Bash) | the Windows zip |
| Linux | the Linux tarball |

Copy the Windows and Linux files into the Mac's release folder, then
`buildkit -p MEDBUILD :tool ci -- :publish` uploads every file there to the GitHub release
`tom_media_demo-v<version>` of `al-the-bear/tom_modules_media` (made when
missing, files of the same name replaced) with `gh`. Raise the demo's
version for a new release. No binary is ever committed.

## In a browser: the demo server

The web build runs best served by `tom_media_demo_server`, from one HTTPS
origin. It finds its model mirror (`/models/`) and its storage
(`/v1/storage`) there, with no `--dart-define`. On bigbeast it runs at
`https://10.8.0.1:47920/`, reachable over the VPN only. Open it in Chrome
once and accept its self-signed certificate. A browser keeps the models and
opens the microphone only on such a secure page.

The server's README says what it serves, how it is deployed
(`sysadm/big_beast_admin/mediademo/deploy.sh`) and where its GitHub token
comes from.

## Running from the source

```sh
flutter run -d macos                                   # or ios, android, windows, linux
flutter run -d chrome --dart-define=MIRROR=http://localhost:8765/
```

The models come from the sherpa-onnx project's release files on GitHub. A
browser needs a mirror with CORS headers: by default its own origin's
`/models/` (the demo server), else the folder `MIRROR` names, as
`tom_media_example`'s README describes. `THREADS` sets sherpa-onnx's
threads (default 2).

```sh
flutter test                              # the shell: every entry, the checks list, the report
flutter test integration_test/start_test.dart -d macos           # the app starts and every entry opens
flutter test integration_test/analysis_check_test.dart -d macos  # the Analysis check, as the Checks page runs it
flutter test integration_test/checks_test.dart -d macos          # every automatic check, and the report
flutter test integration_test/checks_test.dart -d <emulator> --dart-define=MODELS=whisper-base,parakeet-v3
flutter test integration_test/storage_live_test.dart -d macos --dart-define-from-file=<token.json>
flutter test integration_test/folder_bookmark_test.dart -d macos # a folder's bookmark made, resolved, listed and saved into
```

`folder_bookmark_test.dart` runs the runner's bookmarks through the real
channel, on a folder the sandboxed app may always reach. A test cannot pick
a folder outside the app with the dialog. That this survives a restart is
checked by hand: pick a folder, quit, open the app again, then *List the
media there* and *Save the reports*.

`storage_live_test.dart` saves, lists, opens and removes a report and a
recording on GitHub (and in a folder on a desktop) through the platform's
secret store, then forgets the token; `<token.json>` holds
`{"DEMO_GITHUB_TOKEN": "…"}` and is kept out of the repository. Without
it the test skips. Run `flutter clean` afterwards: a build made with a
`--dart-define` holds the value.

`checks_test.dart` takes `CHECKS` and `MODELS` as `--run-checks=` and
`--models=` do. Run the files one at a time: on macOS a second test file can
start before the first application has closed. Under `flutter test` on macOS
the system recognizer asks the terminal for its permission and macOS ends
the application, so `checks_test.dart` leaves the platform recognizers out
(their lines say so); started from the app, they run.

Bundle id `dev.tom.media.tomMediaDemo` (Apple), application id
`dev.tom.media.tom_media_demo` (Android).

## License

BSD 3-Clause. See [LICENSE](LICENSE).
