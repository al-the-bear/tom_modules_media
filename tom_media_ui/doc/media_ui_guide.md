# The media widgets

The widgets take `tom_media_model`'s values and callbacks; they never call a
recorder. An application keeps the state (the session, the level, the
devices) and rebuilds them.

## MediaLevelMeter

Shows an `AudioLevel` as a bar: `level.meter(range: range)` of the way
filled. The colour says how loud: green below `warnDbfs` (−12), amber from
there, red from `clipDbfs` (−3), where sound is about to distort. A null
level (not recording) shows an empty, grey bar. `axis: Axis.vertical` stands
it upright; `thickness` is its height or width. A screen reader hears
`semanticsLabel` and the level in decibels.

Fed from a session:

```dart
session.levels.listen((level) => setState(() => this.level = level));
...
MediaLevelMeter(level: level)
```

## MediaRecordButton

| State | Shows |
| --- | --- |
| `idle` | a red Record button (`onRecord`) |
| `starting` | a waiting button (a camera's first start takes seconds) |
| `recording` | Stop (`onStop`), and Pause beside it when `onPause` is given |
| `paused` | Stop, and Resume (`onResume`) |
| `stopping` | a waiting button while the recording is saved |
| `unavailable` | an inactive button and `unavailableReason` beside it |

With `elapsed` the time recorded is shown while recording, `m:ss`, from an
hour `h:mm:ss` (`MediaRecordButton.formatElapsed`). Leave `onPause` out
where the recorder cannot pause (`capabilities().pause` is false). The
words come from `MediaRecordButtonLabels`.

## MediaDevicePicker

A drop-down of `devices` with `defaultLabel` first, which stands for the
system's default and gives null. `enabled: false` while recording. A
selected device no longer in the list is shown as the default; with no
device at all the field says `emptyLabel`.

## MediaTranscriptView

A `MediaTranscript` as a list: per segment its start (`m:ss`), the
speaker's label where a speaker analysis set one (`withSpeakers`), and the
text. With `onSeek` a row is tapped to jump to the segment's start; where
the segment carries word times, each word is tapped on its own to jump to
the word. `position` (the player's time) marks the segment it falls in.
`speakerName` shows a label as the application names speakers, e.g.
`Speaker 1`; each label has one colour wherever it appears. Without
segments the view says `emptyText`.

## MediaWaveformView

A `Waveform` (an analyzer's minimum and maximum per bucket) drawn across
the width: one vertical line per pixel column over the buckets it covers,
so any number of buckets fits. Under the wave, `speech` (`TimeSpan`s)
marks the stretches of speech as a band and `speakers` (`SpeakerTurn`s)
the turns as a band coloured per speaker, in `MediaTranscriptView`'s
colours; `position` draws a line. With `onSeek` a tap or a drag reports
the time under it (`timeAt`). The view fills the height it is given and
takes `height` where the parent leaves it open; each band of marks is
`markHeight` high. Its semantics read `semanticLabel` and the position.

## MediaSpectrogramView

A `Spectrogram` with time across and the bands from the lowest at the
bottom to the highest at the top (logarithmic, as the analyzer forms
them). More columns than pixels are averaged. Each level between `minDb`
(-100) and `maxDb` (-20) takes a colour on a black, violet, red, orange,
pale yellow scale (`colorFor`), which reads as louder in grey as well;
anything outside is clamped. `position` draws a line; `onSeek` reports the
time of a tap. Its semantics read the frequency range and the length.

## Texts

Every text the widgets show is a parameter with an English default, so an
application passes its own words.
