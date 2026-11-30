/// What is said in a piece of sound, with times.
library;

import 'analysis.dart';
import 'json.dart';

/// One word of a transcript with its time, where the engine gives word
/// times.
final class TranscriptWord {
  const TranscriptWord({
    required this.text,
    required this.start,
    this.end,
    this.confidence,
  });

  /// Reads the JSON form written by [toJson].
  factory TranscriptWord.fromJson(JsonMap json) => TranscriptWord(
    text: jsonRequired<String>(json, 'text'),
    start: jsonDuration(json, 'startMs'),
    end: jsonOptionalDuration(json, 'endMs'),
    confidence: jsonOptional<double>(json, 'confidence'),
  );

  final String text;
  final Duration start;

  /// Where the word ends; null when the engine gives only starts.
  final Duration? end;

  /// Between 0 and 1, where the engine gives one.
  final double? confidence;

  JsonMap toJson() => {
    'startMs': durationToJson(start),
    if (end != null) 'endMs': durationToJson(end!),
    'text': text,
    if (confidence != null) 'confidence': confidence,
  };

  @override
  bool operator ==(Object other) =>
      other is TranscriptWord &&
      other.text == text &&
      other.start == start &&
      other.end == end &&
      other.confidence == confidence;

  @override
  int get hashCode => Object.hash(text, start, end, confidence);

  @override
  String toString() => '$text@$start';
}

/// A stretch of a transcript: what is said between two times.
final class TranscriptSegment {
  const TranscriptSegment({
    required this.start,
    required this.end,
    required this.text,
    this.confidence,
    this.words = const [],
    this.speaker,
  });

  /// Reads the JSON form written by [toJson].
  factory TranscriptSegment.fromJson(JsonMap json) => TranscriptSegment(
    start: jsonDuration(json, 'startMs'),
    end: jsonDuration(json, 'endMs'),
    text: jsonRequired<String>(json, 'text'),
    confidence: jsonOptional<double>(json, 'confidence'),
    speaker: jsonOptional<String>(json, 'speaker'),
    words: jsonList(json, 'words', TranscriptWord.fromJson),
  );

  final Duration start;
  final Duration end;
  final String text;

  /// Between 0 and 1, where the engine gives one.
  final double? confidence;

  /// The words with their times; empty when the engine gives none.
  final List<TranscriptWord> words;

  /// Who speaks, as a label of a speaker analysis; null when not known.
  final String? speaker;

  TimeSpan get span => TimeSpan(start, end);

  /// This segment said by [speaker].
  TranscriptSegment withSpeaker(String? speaker) => TranscriptSegment(
    start: start,
    end: end,
    text: text,
    confidence: confidence,
    words: words,
    speaker: speaker,
  );

  JsonMap toJson() => {
    'startMs': durationToJson(start),
    'endMs': durationToJson(end),
    if (speaker != null) 'speaker': speaker,
    'text': text,
    if (confidence != null) 'confidence': confidence,
    if (words.isNotEmpty) 'words': [for (final w in words) w.toJson()],
  };

  @override
  bool operator ==(Object other) =>
      other is TranscriptSegment &&
      other.start == start &&
      other.end == end &&
      other.text == text &&
      other.confidence == confidence &&
      other.speaker == speaker &&
      listEquals(other.words, words);

  @override
  int get hashCode => Object.hash(start, end, text, confidence, speaker);

  @override
  String toString() =>
      '[$start–$end]${speaker == null ? '' : ' $speaker:'} $text';
}

/// A transcript: the segments in order, the language where it is known, and
/// the engine that made it.
final class MediaTranscript {
  const MediaTranscript({required this.segments, this.language, this.engine});

  /// Reads the JSON form written by [toJson].
  factory MediaTranscript.fromJson(JsonMap json) => MediaTranscript(
    engine: jsonOptional<String>(json, 'engine'),
    language: jsonOptional<String>(json, 'language'),
    segments: jsonList(json, 'segments', TranscriptSegment.fromJson),
  );

  final List<TranscriptSegment> segments;

  /// The language as a BCP 47 tag (`en`, `de-DE`), set or detected; null when
  /// the engine reports none.
  final String? language;

  /// The engine and model that made this transcript, as it names itself.
  final String? engine;

  /// Where the last segment ends; zero for an empty transcript.
  Duration get duration => segments.isEmpty ? Duration.zero : segments.last.end;

  /// Whether any segment names its speaker.
  bool get hasSpeakers => segments.any((s) => s.speaker != null);

  /// Each segment given the speaker of the turn it overlaps longest; a
  /// segment that overlaps no turn keeps the speaker it had.
  MediaTranscript withSpeakers(List<SpeakerTurn> turns) => MediaTranscript(
    engine: engine,
    language: language,
    segments: [
      for (final TranscriptSegment segment in segments)
        segment.withSpeaker(_speakerOf(segment, turns) ?? segment.speaker),
    ],
  );

  static String? _speakerOf(
    TranscriptSegment segment,
    List<SpeakerTurn> turns,
  ) {
    final Map<String, Duration> overlap = {};
    for (final SpeakerTurn turn in turns) {
      final Duration shared = turn.span.overlap(segment.span);
      if (shared > Duration.zero) {
        overlap[turn.speaker] =
            (overlap[turn.speaker] ?? Duration.zero) + shared;
      }
    }
    String? best;
    Duration longest = Duration.zero;
    overlap.forEach((speaker, shared) {
      if (shared > longest) {
        best = speaker;
        longest = shared;
      }
    });
    return best;
  }

  /// The transcript as plain text: a segment a line, the speaker in front
  /// where it changes.
  String toText() {
    final StringBuffer out = StringBuffer();
    String? last;
    for (final TranscriptSegment segment in segments) {
      if (segment.speaker != null && segment.speaker != last) {
        out.write('${segment.speaker}: ');
      }
      last = segment.speaker;
      out.writeln(segment.text.trim());
    }
    return out.toString();
  }

  /// The transcript as SubRip subtitles (`.srt`): numbered cues, times with
  /// a comma before the milliseconds, the speaker in front of the text.
  String toSrt() {
    final StringBuffer out = StringBuffer();
    for (int i = 0; i < segments.length; i++) {
      final TranscriptSegment s = segments[i];
      if (i > 0) {
        out.writeln();
      }
      out
        ..writeln(i + 1)
        ..writeln('${_stamp(s.start, ',')} --> ${_stamp(s.end, ',')}')
        ..writeln(
          '${s.speaker == null ? '' : '${s.speaker}: '}${_cueText(s.text)}',
        );
    }
    return out.toString();
  }

  /// The transcript as WebVTT (`.vtt`): the header, cues with a dot before
  /// the milliseconds, the speaker as a voice span.
  String toWebVtt() {
    final StringBuffer out = StringBuffer('WEBVTT\n');
    for (final TranscriptSegment s in segments) {
      final String text = _cueText(s.text)
          .replaceAll('&', '&amp;')
          .replaceAll('<', '&lt;')
          .replaceAll('>', '&gt;');
      out
        ..writeln()
        ..writeln('${_stamp(s.start, '.')} --> ${_stamp(s.end, '.')}')
        ..writeln(
          s.speaker == null
              ? text
              : '<v ${s.speaker!.replaceAll('>', '')}>$text',
        );
    }
    return out.toString();
  }

  /// A cue's text: trimmed, and without the blank lines and the arrow that
  /// would end or break a cue.
  static String _cueText(String text) => text
      .trim()
      .replaceAll(RegExp(r'\r\n?'), '\n')
      .replaceAll(RegExp(r'\n\s*\n+'), '\n')
      .replaceAll('-->', '->');

  static String _stamp(Duration time, String separator) {
    final int ms = time.isNegative ? 0 : time.inMilliseconds;
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(ms ~/ 3600000)}:${two(ms ~/ 60000 % 60)}:'
        '${two(ms ~/ 1000 % 60)}$separator'
        '${(ms % 1000).toString().padLeft(3, '0')}';
  }

  JsonMap toJson() => {
    if (engine != null) 'engine': engine,
    if (language != null) 'language': language,
    'segments': [for (final s in segments) s.toJson()],
  };

  @override
  bool operator ==(Object other) =>
      other is MediaTranscript &&
      other.engine == engine &&
      other.language == language &&
      listEquals(other.segments, segments);

  @override
  int get hashCode => Object.hash(engine, language, segments.length);

  @override
  String toString() =>
      'MediaTranscript(${segments.length} segments, $language, $engine)';
}
