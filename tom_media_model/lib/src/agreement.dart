/// How far a result agrees with what is known to be right: a transcript's
/// word error rate against a reference text, speech stretches against marked
/// ones, speaker turns against marked speakers.
///
/// For comparing engines and holding them to a bound; the measures of the
/// design's measurements (§ 13.2 and § 14.2 of the audio/video research).
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'analysis.dart';

/// The words of [text] as they are compared: lower case, letters, digits
/// and apostrophes inside a word; everything else separates words.
List<String> comparableWords(String text) => text
    .toLowerCase()
    .replaceAll(RegExp(r"[^\p{L}\p{N}']+", unicode: true), ' ')
    .replaceAll(RegExp(r"(^|\s)'|'(\s|$)"), ' ')
    .split(RegExp(r'\s+'))
    .where((String w) => w.isNotEmpty)
    .toList();

/// The word error rate of [hypothesis] against [reference]: substitutions,
/// deletions and insertions over the number of words of the reference
/// ([comparableWords] of both); 0 when the reference has no words. Can be
/// above 1 when the hypothesis has many words more.
double wordErrorRate(String reference, String hypothesis) {
  final List<String> r = comparableWords(reference);
  final List<String> h = comparableWords(hypothesis);
  List<int> previous = List<int>.generate(h.length + 1, (int i) => i);
  for (int i = 1; i <= r.length; i++) {
    final List<int> current = List<int>.filled(h.length + 1, 0)..[0] = i;
    for (int j = 1; j <= h.length; j++) {
      current[j] = math.min(
        math.min(previous[j] + 1, current[j - 1] + 1),
        previous[j - 1] + (r[i - 1] == h[j - 1] ? 0 : 1),
      );
    }
    previous = current;
  }
  return r.isEmpty ? 0 : previous[h.length] / r.length;
}

/// How far stretches found agree with stretches marked, over frames of
/// 10 ms ([spanAgreement]).
final class SpanAgreement {
  const SpanAgreement({required this.precision, required this.recall});

  /// The share of the time found that is marked.
  final double precision;

  /// The share of the time marked that is found.
  final double recall;

  /// The harmonic mean of [precision] and [recall].
  double get f1 => precision + recall == 0
      ? 0
      : 2 * precision * recall / (precision + recall);

  @override
  String toString() =>
      'SpanAgreement(precision: $precision, recall: $recall, f1: $f1)';
}

/// How far the stretches [found] agree with the stretches [marked] in sound
/// of [length], counted over frames of 10 ms.
SpanAgreement spanAgreement(
  List<TimeSpan> found,
  List<TimeSpan> marked,
  Duration length,
) {
  final int n = _frames(length);
  final Uint8List a = Uint8List(n);
  final Uint8List b = Uint8List(n);
  for (final TimeSpan s in found) {
    _fill(s, n, (int i) => a[i] = 1);
  }
  for (final TimeSpan s in marked) {
    _fill(s, n, (int i) => b[i] = 1);
  }
  int both = 0, onlyFound = 0, onlyMarked = 0;
  for (int i = 0; i < n; i++) {
    if (a[i] == 1 && b[i] == 1) {
      both++;
    } else if (a[i] == 1) {
      onlyFound++;
    } else if (b[i] == 1) {
      onlyMarked++;
    }
  }
  return SpanAgreement(
    precision: both + onlyFound == 0 ? 0 : both / (both + onlyFound),
    recall: both + onlyMarked == 0 ? 0 : both / (both + onlyMarked),
  );
}

/// How far speaker turns found agree with marked ones ([diarizationError]).
final class DiarizationError {
  const DiarizationError({
    required this.rate,
    required this.speakersFound,
    required this.mapping,
  });

  /// Missed speech, false alarm and wrong speaker over the marked speech.
  final double rate;

  /// How many speakers the turns name.
  final int speakersFound;

  /// Each speaker found, mapped to the marked speaker it overlaps most.
  final Map<String, String> mapping;

  @override
  String toString() =>
      'DiarizationError(rate: $rate, speakersFound: $speakersFound)';
}

/// The diarization error rate of the turns [found] against the turns
/// [marked], over frames of 10 ms without a collar: a frame counts as
/// speech where it lies in [speech] and in a marked turn; missed speech,
/// false alarm and wrong speaker are errors. Speakers found are mapped to
/// marked ones by largest overlap, each marked speaker taken once.
DiarizationError diarizationError(
  List<SpeakerTurn> found,
  List<SpeakerTurn> marked,
  List<TimeSpan> speech,
  Duration length,
) {
  final int n = _frames(length);
  final List<String?> truth = List<String?>.filled(n, null);
  final Uint8List isSpeech = Uint8List(n);
  for (final TimeSpan s in speech) {
    _fill(s, n, (int i) => isSpeech[i] = 1);
  }
  for (final SpeakerTurn m in marked) {
    _fill(m.span, n, (int i) {
      if (isSpeech[i] == 1) truth[i] = m.speaker;
    }, exactStart: true);
  }
  final List<String?> hyp = List<String?>.filled(n, null);
  for (final SpeakerTurn t in found) {
    _fill(t.span, n, (int i) => hyp[i] = t.speaker);
  }
  final Map<(String, String), int> overlap = {};
  for (int i = 0; i < n; i++) {
    final String? h = hyp[i];
    final String? t = truth[i];
    if (h != null && t != null) overlap[(h, t)] = (overlap[(h, t)] ?? 0) + 1;
  }
  final List<MapEntry<(String, String), int>> pairs = overlap.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  final Map<String, String> mapping = {};
  final Set<String> taken = {};
  for (final MapEntry<(String, String), int> p in pairs) {
    if (!mapping.containsKey(p.key.$1) && !taken.contains(p.key.$2)) {
      mapping[p.key.$1] = p.key.$2;
      taken.add(p.key.$2);
    }
  }
  int frames = 0, errors = 0;
  for (int i = 0; i < n; i++) {
    final String? t = truth[i];
    final String? h = hyp[i];
    if (t != null) {
      frames++;
      if (h == null || mapping[h] != t) errors++;
    } else if (h != null) {
      errors++;
    }
  }
  return DiarizationError(
    rate: frames == 0 ? 0 : errors / frames,
    speakersFound: {for (final SpeakerTurn t in found) t.speaker}.length,
    mapping: mapping,
  );
}

int _frames(Duration length) => (length.inMicroseconds / 10000).ceil();

/// Calls [mark] for every 10 ms frame [span] touches (from the frame its
/// start falls in to the frame its end falls in); with [exactStart] only
/// from the first frame that begins at or after its start.
void _fill(
  TimeSpan span,
  int n,
  void Function(int frame) mark, {
  bool exactStart = false,
}) {
  final int from = (span.start.inMicroseconds / 10000).floor();
  final int to = (span.end.inMicroseconds / 10000).ceil();
  for (int i = math.max(0, from); i < math.min(n, to); i++) {
    if (exactStart && i * 10000 < span.start.inMicroseconds) continue;
    mark(i);
  }
}
