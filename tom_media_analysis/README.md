# tom_media_analysis

> **Attribution.** The Tom Framework is developed by Peter Nicolai Alexis Kyaw.
> These packages are BSD-3-Clause licensed.

The audio analysis API of the Tom media packages: what an application
analyses sound through. It holds interfaces and no implementation, so
depending on it brings no engine and no model. The implementations are
packages of their own, and an application names the ones it wants: an
application that wants a loudness figure takes the pure-Dart one and no
speech engine. The repository's README says which packages exist.

## Features

- **Signal figures.** `MediaSignalAnalyzer` is fed sound chunk by chunk and
  gives an `AudioAnalysis`: peak and RMS, EBU R128 loudness, and a waveform
  and a spectrogram for display. It never holds the sound; `analyze` feeds
  it a whole stream with progress and cancellation.
- **Tempo and key.** `MediaMusicAnalyzer` is fed the same way and gives a
  `MusicAnalysis`: the tempo and the key of music, each as two candidates
  (the tempo's half or double, the key's second choice), null where there
  is none.
- **Speech stretches.** `MediaSpeechDetector` finds where somebody speaks.
- **Speakers.** `MediaSpeakerAnalyzer` tells who speaks when, with the
  number of speakers when the application knows it; the turns join with a
  transcript by `MediaTranscript.withSpeakers`.
- **Sound events.** `MediaSoundEventAnalyzer` names the kinds of sound
  heard (speech, music, a tone) with their probabilities.
- **Capabilities first.** Every analyzer answers `capabilities()`: an
  analysis that does not exist on a platform says so, with the reason,
  before it is started.
- **Fakes.** `testing.dart` has a fake of each interface.

## Installation

Add it from pub.dev, together with the implementation an application chooses:

```yaml
dependencies:
  tom_media_analysis: ^0.1.2
```

Inside the Tom workspace the packages are taken by path (`path: ../tom_media_analysis`).

## Quick start

```dart
import 'package:tom_media_analysis/tom_media_analysis.dart';

Future<void> measure(
  MediaSignalAnalyzer signal,
  MediaSpeakerAnalyzer speakers,
  Stream<AudioChunk> Function() sound,
  MediaTranscript transcript,
) async {
  final AudioAnalysis result = await signal.analyze(sound());
  print('${result.loudness.integrated} LUFS, peak ${result.peakDbfs} dBFS');

  final can = await speakers.capabilities();
  if (can.available) {
    final turns = await speakers.separate(sound());
    print(transcript.withSpeakers(turns).toText());
  } else {
    print(can.reason);
  }
}
```

The whole example is
[example/tom_media_analysis_example.dart](example/tom_media_analysis_example.dart).

## Documentation

- [doc/analysis_guide.md](doc/analysis_guide.md): the contract of the
  analyzers, for applications and for implementations.
- [doc/api/api_summary_index.md](doc/api/api_summary_index.md): the API
  summary.

## License

BSD 3-Clause. See [LICENSE](LICENSE).
