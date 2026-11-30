/// What an analysis of sound gives.
library;

import 'dart:typed_data';

import 'json.dart';

/// A stretch of time in a piece of media.
final class TimeSpan {
  /// A stretch from [start] to [end], which is not before [start].
  const TimeSpan(this.start, this.end);

  /// Reads the JSON form written by [toJson].
  factory TimeSpan.fromJson(JsonMap json) =>
      TimeSpan(jsonDuration(json, 'startMs'), jsonDuration(json, 'endMs'));

  final Duration start;
  final Duration end;

  Duration get duration => end - start;

  /// How long this stretch and [other] overlap; zero when they do not.
  Duration overlap(TimeSpan other) {
    final Duration from = start > other.start ? start : other.start;
    final Duration to = end < other.end ? end : other.end;
    return to > from ? to - from : Duration.zero;
  }

  JsonMap toJson() => {
    'startMs': durationToJson(start),
    'endMs': durationToJson(end),
  };

  @override
  bool operator ==(Object other) =>
      other is TimeSpan && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);

  @override
  String toString() => '$start–$end';
}

/// A stretch in which one speaker talks. Speakers are told apart, not
/// identified: [speaker] is a label of this analysis (`S1`, `S2`).
final class SpeakerTurn {
  const SpeakerTurn({required this.span, required this.speaker});

  /// Reads the JSON form written by [toJson].
  factory SpeakerTurn.fromJson(JsonMap json) => SpeakerTurn(
    span: TimeSpan.fromJson(json),
    speaker: jsonRequired<String>(json, 'speaker'),
  );

  final TimeSpan span;
  final String speaker;

  JsonMap toJson() => {...span.toJson(), 'speaker': speaker};

  @override
  bool operator ==(Object other) =>
      other is SpeakerTurn && other.span == span && other.speaker == speaker;

  @override
  int get hashCode => Object.hash(span, speaker);

  @override
  String toString() => '$speaker $span';
}

/// A kind of sound heard, with how sure the model is.
final class SoundEvent {
  const SoundEvent({required this.name, required this.probability});

  /// Reads the JSON form written by [toJson].
  factory SoundEvent.fromJson(JsonMap json) => SoundEvent(
    name: jsonRequired<String>(json, 'name'),
    probability: jsonRequired<double>(json, 'probability'),
  );

  /// The class as the model names it (`Speech`, `Music`).
  final String name;

  /// Between 0 and 1.
  final double probability;

  JsonMap toJson() => {'name': name, 'probability': probability};

  @override
  bool operator ==(Object other) =>
      other is SoundEvent &&
      other.name == name &&
      other.probability == probability;

  @override
  int get hashCode => Object.hash(name, probability);

  @override
  String toString() => '$name ${(probability * 100).round()} %';
}

/// Loudness after EBU R128. A figure is null where the sound was too short
/// or too quiet for it to be defined.
final class Loudness {
  const Loudness({this.integrated, this.shortTermMax, this.range});

  /// Reads the JSON form written by [toJson].
  factory Loudness.fromJson(JsonMap json) => Loudness(
    integrated: jsonOptional<double>(json, 'integratedLufs'),
    shortTermMax: jsonOptional<double>(json, 'shortTermMaxLufs'),
    range: jsonOptional<double>(json, 'rangeLu'),
  );

  /// The programme loudness of the whole, in LUFS.
  final double? integrated;

  /// The largest short-term (3 s) loudness, in LUFS.
  final double? shortTermMax;

  /// The loudness range, in LU.
  final double? range;

  JsonMap toJson() => {
    if (integrated != null) 'integratedLufs': integrated,
    if (shortTermMax != null) 'shortTermMaxLufs': shortTermMax,
    if (range != null) 'rangeLu': range,
  };

  @override
  bool operator ==(Object other) =>
      other is Loudness &&
      other.integrated == integrated &&
      other.shortTermMax == shortTermMax &&
      other.range == range;

  @override
  int get hashCode => Object.hash(integrated, shortTermMax, range);

  @override
  String toString() => 'Loudness(${toJson()})';
}

/// The shape of a sound for display: the lowest and the highest sample of
/// each of a fixed number of buckets, whatever the sound's length.
final class Waveform {
  Waveform({required this.min, required this.max, required this.duration})
    : assert(min.length == max.length);

  /// Reads the JSON form written by [toJson].
  factory Waveform.fromJson(JsonMap json) {
    final Float32List min = jsonFloats(json, 'min');
    final Float32List max = jsonFloats(json, 'max');
    if (min.length != max.length) {
      throw MediaJsonException('"min" and "max" differ in length', json);
    }
    return Waveform(
      min: min,
      max: max,
      duration: jsonDuration(json, 'durationMs'),
    );
  }

  /// The lowest sample of each bucket, between -1 and 1.
  final Float32List min;

  /// The highest sample of each bucket, between -1 and 1.
  final Float32List max;

  /// The time the buckets cover together.
  final Duration duration;

  /// The number of buckets.
  int get length => max.length;

  JsonMap toJson() => {
    'durationMs': durationToJson(duration),
    'min': floatsToJson(min),
    'max': floatsToJson(max),
  };

  @override
  bool operator ==(Object other) =>
      other is Waveform &&
      other.duration == duration &&
      listEquals(other.min, min) &&
      listEquals(other.max, max);

  @override
  int get hashCode => Object.hash(duration, length);

  @override
  String toString() => 'Waveform($length buckets over $duration)';
}

/// The frequencies of a sound over time for display: columns over time, each
/// holding the level of every frequency band in decibels, the lowest band
/// first.
final class Spectrogram {
  Spectrogram({
    required this.columns,
    required this.bands,
    required this.minHz,
    required this.maxHz,
    required this.duration,
  }) : assert(columns.every((c) => c.length == bands));

  /// Reads the JSON form written by [toJson].
  factory Spectrogram.fromJson(JsonMap json) {
    final int bands = jsonRequired<int>(json, 'bands');
    final Float32List levels = jsonFloats(json, 'levels');
    if (bands <= 0 || levels.length % bands != 0) {
      throw MediaJsonException(
        '"levels" is not a whole number of columns of $bands bands',
        json,
      );
    }
    return Spectrogram(
      columns: [
        for (int at = 0; at < levels.length; at += bands)
          Float32List.sublistView(levels, at, at + bands),
      ],
      bands: bands,
      minHz: jsonRequired<double>(json, 'minHz'),
      maxHz: jsonRequired<double>(json, 'maxHz'),
      duration: jsonDuration(json, 'durationMs'),
    );
  }

  /// One column per stretch of time, each [bands] levels in decibels.
  final List<Float32List> columns;

  /// Frequency bands a column, spaced logarithmically from [minHz] to
  /// [maxHz].
  final int bands;

  final double minHz;
  final double maxHz;

  /// The time the columns cover together.
  final Duration duration;

  JsonMap toJson() {
    final Float32List levels = Float32List(columns.length * bands);
    for (int c = 0; c < columns.length; c++) {
      levels.setAll(c * bands, columns[c]);
    }
    return {
      'durationMs': durationToJson(duration),
      'bands': bands,
      'minHz': minHz,
      'maxHz': maxHz,
      'levels': floatsToJson(levels),
    };
  }

  @override
  bool operator ==(Object other) {
    if (other is! Spectrogram ||
        other.bands != bands ||
        other.minHz != minHz ||
        other.maxHz != maxHz ||
        other.duration != duration ||
        other.columns.length != columns.length) {
      return false;
    }
    for (int c = 0; c < columns.length; c++) {
      if (!listEquals(other.columns[c], columns[c])) {
        return false;
      }
    }
    return true;
  }

  @override
  int get hashCode =>
      Object.hash(bands, minHz, maxHz, duration, columns.length);

  @override
  String toString() =>
      'Spectrogram(${columns.length} columns of $bands bands over $duration)';
}

/// The figures of a sound's signal: how loud it is, and its shape for
/// display.
final class AudioAnalysis {
  const AudioAnalysis({
    required this.duration,
    required this.peakDbfs,
    required this.rmsDbfs,
    required this.loudness,
    this.truePeakDbtp,
    this.waveform,
    this.spectrogram,
  });

  /// Reads the JSON form written by [toJson].
  factory AudioAnalysis.fromJson(JsonMap json) {
    JsonMap? object(String key) => json[key] == null
        ? null
        : jsonRequired<Map<Object?, Object?>>(json, key).cast();
    final JsonMap? waveform = object('waveform');
    final JsonMap? spectrogram = object('spectrogram');
    return AudioAnalysis(
      duration: jsonDuration(json, 'durationMs'),
      peakDbfs: jsonRequired<double>(json, 'peakDbfs'),
      rmsDbfs: jsonRequired<double>(json, 'rmsDbfs'),
      truePeakDbtp: jsonOptional<double>(json, 'truePeakDbtp'),
      loudness: Loudness.fromJson(object('loudness') ?? const {}),
      waveform: waveform == null ? null : Waveform.fromJson(waveform),
      spectrogram: spectrogram == null
          ? null
          : Spectrogram.fromJson(spectrogram),
    );
  }

  /// The length of the sound analysed.
  final Duration duration;

  /// The largest sample, in decibels below full scale.
  final double peakDbfs;

  /// The root mean square of the samples, in decibels below full scale.
  final double rmsDbfs;

  /// The true peak (between the samples), in dBTP, where it was measured.
  final double? truePeakDbtp;

  final Loudness loudness;

  /// The shape for display, where it was asked for.
  final Waveform? waveform;

  /// The frequencies over time for display, where they were asked for.
  final Spectrogram? spectrogram;

  JsonMap toJson() => {
    'durationMs': durationToJson(duration),
    'peakDbfs': peakDbfs,
    'rmsDbfs': rmsDbfs,
    if (truePeakDbtp != null) 'truePeakDbtp': truePeakDbtp,
    'loudness': loudness.toJson(),
    if (waveform != null) 'waveform': waveform!.toJson(),
    if (spectrogram != null) 'spectrogram': spectrogram!.toJson(),
  };

  @override
  bool operator ==(Object other) =>
      other is AudioAnalysis &&
      other.duration == duration &&
      other.peakDbfs == peakDbfs &&
      other.rmsDbfs == rmsDbfs &&
      other.truePeakDbtp == truePeakDbtp &&
      other.loudness == loudness &&
      other.waveform == waveform &&
      other.spectrogram == spectrogram;

  @override
  int get hashCode => Object.hash(duration, peakDbfs, rmsDbfs, loudness);

  @override
  String toString() =>
      'AudioAnalysis($duration, peak $peakDbfs dBFS, $loudness)';
}
