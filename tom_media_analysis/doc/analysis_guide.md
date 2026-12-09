# Audio analysis: the contract

What an application may rely on and what an implementation of
`tom_media_analysis` has to do. The symbols are listed in
[api/api_summary_media_analysis.md](api/api_summary_media_analysis.md); the
values (`AudioAnalysis`, `Loudness`, `Waveform`, `Spectrogram`,
`MusicAnalysis`, `TimeSpan`, `SpeakerTurn`, `SoundEvent`, `AudioChunk`) are
those of `tom_media_model`,
which this package exports.

## Five kinds of analysis, five interfaces

| Interface | Gives | Needs |
| --- | --- | --- |
| `MediaSignalAnalyzer` | `AudioAnalysis`: levels, loudness, waveform, spectrogram | the samples alone |
| `MediaMusicAnalyzer` | `MusicAnalysis`: tempo and key, each as two candidates | the samples alone |
| `MediaSpeechDetector` | `List<TimeSpan>`: where somebody speaks | a model |
| `MediaSpeakerAnalyzer` | `List<SpeakerTurn>`: who speaks when | models, and the whole sound at once |
| `MediaSoundEventAnalyzer` | `List<SoundEvent>`: the kinds of sound heard | a model |

They are separate so that an application takes what it uses. All implement
`MediaAnalyzer`: `capabilities()` and `dispose()`.

## Capabilities

`capabilities()` answers a `MediaCapability`. An analysis that does not
exist on a platform (sound events in a browser), or whose model is not
there, is unavailable with the reason in words, and a call made anyway
throws the typed error of that reason.

## The signal analyzer

It is a streaming analyzer, fed in order and finished once:

```dart
final analyzer = ...;              // one analyzer per sound
await for (final chunk in sound) {
  analyzer.add(chunk);
}
final AudioAnalysis result = analyzer.finish();
```

- Every chunk has the format of the first.
- It holds no more than its figures need: an hour of sound costs the
  memory of a minute. The waveform and the spectrogram have a fixed number
  of buckets and columns whatever the length.
- After `finish` nothing can be added; a new sound takes a new analyzer.

`analyze(sound, total:, onProgress:, cancel:)` does the loop: it adds every
chunk, tells the progress against `total`, ends with
`TomOperationCancelled` when the token is cancelled, and finishes.

What the figures mean is in the model's guide: `peakDbfs` and `rmsDbfs` in
decibels below full scale, `Loudness` after EBU R128 in LUFS and LU (null
where the sound is too short or too quiet for a figure).

## The music analyzer

`MediaMusicAnalyzer` streams like the signal analyzer — `add`, `finish`
once, and `analyze(sound, total:, onProgress:, cancel:)` — and finishes
with a `MusicAnalysis`:

- `tempo`: a `MusicTempo` with `bpm`, an `alternative` (its half or
  double, whichever the sound supports better) and a `confidence` from 0
  to 1; null for sound without a beat (speech, noise, a held tone) or too
  short to tell.
- `key`: a `MusicKeyEstimate` with the `key`, an `alternative` (the
  second choice) and, where the analyzer gives one, a `confidence` from 0
  to 1: how far the key stands above every key unrelated to it (its
  fifths, relative and parallel key, the usual second choices, are not
  counted against it); null for sound without a key (drums alone, speech,
  noise, a single tone).

Neither the octave of a tempo nor a key against its near keys can be
decided from the sound often enough to show one answer: an application
shows both candidates and lets the user pick.

## The model-based analyzers

Each has `inputFormat`, the `PcmFormat` it takes sound in, and takes a
stream of chunks in that format from the start of the sound.

- `detect(sound)`: the stretches of speech, in order.
- `separate(sound, speakers:)`: the turns, in order, labelled `S1`, `S2`
  and so on. Speakers are told apart, not identified. `speakers` is their
  number when the application knows it, which makes the result better; null
  lets the analyzer decide. The analyzer holds the whole sound while it
  works.
- `tag(sound, top:)`: the `top` likeliest kinds of sound, the likeliest
  first, by the model's names for them.

All three take `onProgress` and a cancellation token.

Joining speakers with a transcript is the model's:
`transcript.withSpeakers(turns)` gives each segment the speaker whose turns
overlap it longest.

## Testing with the fakes

`package:tom_media_analysis/testing.dart` exports the API and four fakes
that measure nothing:

```dart
final speakers = FakeSpeakerAnalyzer(
  turns: const [
    SpeakerTurn(
      span: TimeSpan(Duration.zero, Duration(seconds: 2)),
      speaker: 'S1',
    ),
  ],
);
final events = FakeSoundEventAnalyzer(
  capability: const MediaCapability.unavailable(
    'Sound events are not available in a browser.',
  ),
);
```

- `FakeSignalAnalyzer` keeps the chunks `added` and answers `result` with
  the duration of what it was fed.
- `FakeSpeechDetector`, `FakeSpeakerAnalyzer` and `FakeSoundEventAnalyzer`
  read the sound to its end (so progress and cancellation behave as with a
  model) and answer `stretches`, `turns` and `events`.
- Each takes a `capability` to play an analysis that is not there.
