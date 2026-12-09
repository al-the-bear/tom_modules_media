/// The music figures of a sound: its tempo and its key, each given as two
/// candidates.
library;

import 'json.dart';

/// Whether a key is major or minor.
enum MusicMode {
  major,
  minor;

  /// Reads the name written by [name].
  static MusicMode parse(String name) => switch (name) {
    'major' => major,
    'minor' => minor,
    _ => throw MediaJsonException('unknown mode "$name"'),
  };
}

/// A key: a tonic and a mode.
final class MusicKey {
  /// [tonic] is a pitch class, 0 = C to 11 = B.
  const MusicKey(this.tonic, this.mode)
    : assert(tonic >= 0 && tonic < 12, 'a pitch class is 0 to 11');

  /// Reads a name as [name] writes it (`C`, `A#m`); a flat (`Bb`, `Ebm`)
  /// is read as the sharp of the same pitch.
  factory MusicKey.parse(String name) {
    final bool minor = name.endsWith('m');
    final String note = minor ? name.substring(0, name.length - 1) : name;
    final int index = _pitchIndex(note);
    if (index < 0) {
      throw MediaJsonException('not a key: "$name"');
    }
    return MusicKey(index, minor ? MusicMode.minor : MusicMode.major);
  }

  /// Reads the JSON form written by [toJson].
  factory MusicKey.fromJson(JsonMap json) {
    final String tonic = jsonRequired<String>(json, 'tonic');
    final int index = _pitchIndex(tonic);
    if (index < 0) {
      throw MediaJsonException('"tonic" is not a pitch: "$tonic"', json);
    }
    return MusicKey(index, MusicMode.parse(jsonRequired<String>(json, 'mode')));
  }

  /// The pitch classes' names, with sharps: `C`, `C#` … `B`.
  static const List<String> pitchNames = [
    'C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B', //
  ];

  static const Map<String, String> _flats = {
    'Db': 'C#',
    'Eb': 'D#',
    'Gb': 'F#',
    'Ab': 'G#',
    'Bb': 'A#',
  };

  static int _pitchIndex(String note) =>
      pitchNames.indexOf(_flats[note] ?? note);

  /// The tonic's pitch class, 0 = C to 11 = B.
  final int tonic;

  final MusicMode mode;

  /// The tonic's name with sharps (`A#`).
  String get tonicName => pitchNames[tonic];

  /// The short name: the tonic, with `m` for minor (`C`, `A#m`).
  String get name => tonicName + (mode == MusicMode.minor ? 'm' : '');

  /// The key with the same notes and the other mode: A minor for C major,
  /// C major for A minor.
  MusicKey get relative => mode == MusicMode.major
      ? MusicKey((tonic + 9) % 12, MusicMode.minor)
      : MusicKey((tonic + 3) % 12, MusicMode.major);

  JsonMap toJson() => {'tonic': tonicName, 'mode': mode.name};

  @override
  bool operator ==(Object other) =>
      other is MusicKey && other.tonic == tonic && other.mode == mode;

  @override
  int get hashCode => Object.hash(tonic, mode);

  @override
  String toString() => name;
}

/// The tempo of a sound, with the half or double of it that may be meant.
///
/// Telling a beat from its half or double is where tempo estimation is
/// weakest: a hip-hop loop at 84 BPM has a hi-hat at 168. [bpm] is the more
/// likely reading, [alternative] the other, and either may be the one a
/// listener would tap.
final class MusicTempo {
  const MusicTempo({
    required this.bpm,
    required this.alternative,
    required this.confidence,
  });

  /// Reads the JSON form written by [toJson].
  factory MusicTempo.fromJson(JsonMap json) => MusicTempo(
    bpm: jsonRequired<double>(json, 'bpm'),
    alternative: jsonRequired<double>(json, 'alternativeBpm'),
    confidence: jsonRequired<double>(json, 'confidence'),
  );

  /// Beats per minute, the more likely reading.
  final double bpm;

  /// The half or double of [bpm], the other reading.
  final double alternative;

  /// How strongly the beat repeats, 0 to 1: a steady loop nears 1, live
  /// music lies lower. It says that there is a beat, not which of [bpm]
  /// and [alternative] it is.
  final double confidence;

  JsonMap toJson() => {
    'bpm': bpm,
    'alternativeBpm': alternative,
    'confidence': confidence,
  };

  @override
  bool operator ==(Object other) =>
      other is MusicTempo &&
      other.bpm == bpm &&
      other.alternative == alternative &&
      other.confidence == confidence;

  @override
  int get hashCode => Object.hash(bpm, alternative, confidence);

  @override
  String toString() =>
      'MusicTempo(${bpm.toStringAsFixed(1)} or '
      '${alternative.toStringAsFixed(1)} BPM)';
}

/// The key of a sound as two candidates, and how sure the first is.
///
/// The second choice is usually a neighbour of the first: its relative
/// key, a fifth away, or the chord a whole step below the tonic in modal
/// music. Either may be right.
final class MusicKeyEstimate {
  const MusicKeyEstimate({
    required this.key,
    required this.alternative,
    this.confidence,
  });

  /// Reads the JSON form written by [toJson].
  factory MusicKeyEstimate.fromJson(JsonMap json) => MusicKeyEstimate(
    key: MusicKey.fromJson(jsonRequired<JsonMap>(json, 'key')),
    alternative: MusicKey.fromJson(jsonRequired<JsonMap>(json, 'alternative')),
    confidence: jsonOptional<double>(json, 'confidence'),
  );

  /// The more likely key.
  final MusicKey key;

  /// The second choice.
  final MusicKey alternative;

  /// How far [key] stands above every key unrelated to it, 0 to 1; null
  /// where the analyzer gives none. The keys related to [key] (its fifths,
  /// its relative and its parallel key) are left out of the comparison,
  /// since telling them apart is what [alternative] is for: a high value
  /// says that the key lies in that neighbourhood, not which of the
  /// neighbours it is.
  final double? confidence;

  JsonMap toJson() => {
    'key': key.toJson(),
    'alternative': alternative.toJson(),
    'confidence': ?confidence,
  };

  @override
  bool operator ==(Object other) =>
      other is MusicKeyEstimate &&
      other.key == key &&
      other.alternative == alternative &&
      other.confidence == confidence;

  @override
  int get hashCode => Object.hash(key, alternative, confidence);

  @override
  String toString() => '$key (or $alternative)';
}

/// The music figures of one sound. A figure is null where the sound has
/// none: no beat (speech, noise, a held tone) or no key (drums, speech,
/// noise, a single tone).
final class MusicAnalysis {
  const MusicAnalysis({required this.duration, this.tempo, this.key});

  /// Reads the JSON form written by [toJson].
  factory MusicAnalysis.fromJson(JsonMap json) {
    final JsonMap? tempo = jsonOptional<JsonMap>(json, 'tempo');
    final JsonMap? key = jsonOptional<JsonMap>(json, 'key');
    return MusicAnalysis(
      duration: jsonDuration(json, 'durationMs'),
      tempo: tempo == null ? null : MusicTempo.fromJson(tempo),
      key: key == null ? null : MusicKeyEstimate.fromJson(key),
    );
  }

  /// The length analysed.
  final Duration duration;

  final MusicTempo? tempo;

  final MusicKeyEstimate? key;

  JsonMap toJson() => {
    'durationMs': durationToJson(duration),
    if (tempo != null) 'tempo': tempo!.toJson(),
    if (key != null) 'key': key!.toJson(),
  };

  @override
  bool operator ==(Object other) =>
      other is MusicAnalysis &&
      other.duration == duration &&
      other.tempo == tempo &&
      other.key == key;

  @override
  int get hashCode => Object.hash(duration, tempo, key);

  @override
  String toString() => 'MusicAnalysis(${toJson()})';
}
