/// Tempo and key: the seam through which the host gives its music
/// analyzer, how the figures read on a screen and in a report, and how the
/// check holds them to a fixture's tempo and key.
library;

import 'package:flutter/widgets.dart';
import 'package:tom_media_analysis/tom_media_analysis.dart';

/// Makes a new music analyzer; one analyzer measures one sound. The host
/// gives its implementation (`tom_media_analysis_dart`'s
/// `DartMusicAnalyzer` in the examples and the demo), so the kit names
/// none.
typedef MusicAnalyzerFactory = MediaMusicAnalyzer Function();

/// [key] in words: `A minor`.
String musicKeyName(MusicKey key) => '${key.tonicName} ${key.mode.name}';

String _bpm(double bpm) => bpm.toStringAsFixed(1);

String _confidence(double? c) =>
    c == null ? 'no confidence given' : 'confidence ${c.toStringAsFixed(2)}';

/// The tempo in words: `120.0 BPM, or 60.0 BPM (confidence 0.83)`, or that
/// there is none.
String musicTempoText(MusicTempo? tempo) => tempo == null
    ? 'Tempo: none (no beat)'
    : 'Tempo: ${_bpm(tempo.bpm)} BPM, or ${_bpm(tempo.alternative)} BPM '
          '(${_confidence(tempo.confidence)})';

/// The key in words: `A minor, or C major (confidence 0.42)`, or that
/// there is none.
String musicKeyText(MusicKeyEstimate? key) => key == null
    ? 'Key: none (no key)'
    : 'Key: ${musicKeyName(key.key)}, or ${musicKeyName(key.alternative)} '
          '(${_confidence(key.confidence)})';

/// The tempo and the key of [music], one line each; nothing while there is
/// no analysis yet.
class MusicFiguresView extends StatelessWidget {
  const MusicFiguresView({super.key, required this.music});

  final MusicAnalysis? music;

  @override
  Widget build(BuildContext context) {
    final MusicAnalysis? m = music;
    if (m == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(musicTempoText(m.tempo), key: const Key('music-tempo')),
        Text(musicKeyText(m.key), key: const Key('music-key')),
      ],
    );
  }
}

/// [music] as the check's report has it.
Map<String, Object?> musicFigures(MusicAnalysis music) => {
  'tempo': music.tempo == null
      ? null
      : {
          'bpm': _round(music.tempo!.bpm),
          'alternative': _round(music.tempo!.alternative),
          'confidence': _round(music.tempo!.confidence),
        },
  'key': music.key == null
      ? null
      : {
          'key': musicKeyName(music.key!.key),
          'alternative': musicKeyName(music.key!.alternative),
          'confidence': music.key!.confidence == null
              ? null
              : _round(music.key!.confidence!),
        },
};

double _round(double v) => (v * 100).round() / 100;

/// How far a tempo may lie from a fixture's, as a share of it.
const double musicTempoBound = 0.04;

/// What [music] misses of [truth], a fixture's JSON: its `bpm` (either
/// candidate within [musicTempoBound]) and its `key` (`A minor`; the first
/// or the second candidate). With [expectNoKey] (speech) a key found is a
/// miss. Empty when nothing is missed.
List<String> musicMisses(
  MusicAnalysis music,
  Map<String, Object?> truth, {
  bool expectNoKey = false,
}) {
  final List<String> misses = [];
  final num? bpm = truth['bpm'] as num?;
  if (bpm != null) {
    final MusicTempo? t = music.tempo;
    bool near(double v) => (v - bpm).abs() <= bpm * musicTempoBound;
    if (t == null) {
      misses.add('no tempo where $bpm BPM was made');
    } else if (!near(t.bpm) && !near(t.alternative)) {
      misses.add(
        'tempo ${_bpm(t.bpm)} or ${_bpm(t.alternative)} BPM where $bpm '
        'was made',
      );
    }
  }
  final String? keyName = truth['key'] as String?;
  if (keyName != null) {
    final MusicKeyEstimate? k = music.key;
    if (k == null) {
      misses.add('no key where $keyName was made');
    } else if (musicKeyName(k.key) != keyName &&
        musicKeyName(k.alternative) != keyName) {
      misses.add(
        'key ${musicKeyName(k.key)} or ${musicKeyName(k.alternative)} where '
        '$keyName was made',
      );
    }
  }
  if (expectNoKey && music.key != null) {
    misses.add('a key (${musicKeyName(music.key!.key)}) in speech');
  }
  return misses;
}
