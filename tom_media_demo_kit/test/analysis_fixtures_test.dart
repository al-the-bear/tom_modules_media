import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_media_demo_kit/analysis.dart';
import 'package:tom_media_model/tom_media_model.dart';

/// A fixture's references, read from the package's own assets.
Map<String, Object?> truthOf(String fixture) =>
    (jsonDecode(File('assets/analysis/$fixture.json').readAsStringSync())
            as Map<Object?, Object?>)
        .cast<String, Object?>();

List<TimeSpan> speechOf(Map<String, Object?> truth) => [
  for (final List<Object?> s
      in (truth['speech']! as List<Object?>).cast<List<Object?>>())
    TimeSpan(
      Duration(milliseconds: ((s[0]! as num) * 1000).round()),
      Duration(milliseconds: ((s[1]! as num) * 1000).round()),
    ),
];

Duration lengthOf(Map<String, Object?> truth) =>
    Duration(milliseconds: ((truth['seconds']! as num) * 1000).round());

void main() {
  test("en_two's speakers are its six readers, not the two sexes", () {
    final List<SpeakerTurn> turns = AnalysisFixtures.speakerTurns(
      truthOf('en_two'),
    );
    expect(turns, hasLength(6));
    expect({for (final SpeakerTurn t in turns) t.speaker}, hasLength(6));
    expect(turns.first.speaker, startsWith('fleurs:'));
  });

  test("en_dialogue's speakers are its two LibriSpeech readers", () {
    final List<SpeakerTurn> turns = AnalysisFixtures.speakerTurns(
      truthOf('en_dialogue'),
    );
    expect(
      {for (final SpeakerTurn t in turns) t.speaker},
      {'librispeech:2277', 'librispeech:1272'},
    );
  });

  test('a separation that finds every reader scores no error against the '
      'readers, and a high one against the sexes', () {
    final Map<String, Object?> truth = truthOf('en_two');
    final List<SpeakerTurn> readers = AnalysisFixtures.speakerTurns(truth);
    // A separation that finds every reader: each reader a speaker of its
    // own, over the speech of their sentence (turns follow the speech, so
    // the pauses inside a sentence are not claimed).
    final List<TimeSpan> speech = speechOf(truth);
    final List<SpeakerTurn> found = [
      for (int i = 0; i < readers.length; i++)
        for (final TimeSpan s in speech)
          if (s.start < readers[i].span.end && readers[i].span.start < s.end)
            SpeakerTurn(
              span: TimeSpan(
                s.start > readers[i].span.start
                    ? s.start
                    : readers[i].span.start,
                s.end < readers[i].span.end ? s.end : readers[i].span.end,
              ),
              speaker: 'S${i + 1}',
            ),
    ];
    final DiarizationError byReader = diarizationError(
      found,
      readers,
      speechOf(truth),
      lengthOf(truth),
    );
    expect(byReader.rate, lessThan(0.01));
    // The coarser `speaker` label (the reader's sex) is the wrong
    // reference for a separation not told the number of speakers: the same
    // answer reads as two thirds wrong.
    final List<SpeakerTurn> sexes = [
      for (final Map<Object?, Object?> s
          in (truth['sentences']! as List<Object?>)
              .cast<Map<Object?, Object?>>())
        SpeakerTurn(
          span: TimeSpan(
            Duration(milliseconds: ((s['start']! as num) * 1000).round()),
            Duration(milliseconds: ((s['end']! as num) * 1000).round()),
          ),
          speaker: s['speaker']! as String,
        ),
    ];
    expect(
      diarizationError(found, sexes, speechOf(truth), lengthOf(truth)).rate,
      greaterThan(AnalysisBounds.diarizationError['en_two']!),
    );
  });

  test('a sentence without a voice falls back to its speaker label', () {
    final List<SpeakerTurn> turns = AnalysisFixtures.speakerTurns({
      'sentences': [
        {'start': 0, 'end': 1.5, 'speaker': 'speaker 7'},
      ],
    });
    expect(turns.single.speaker, 'speaker 7');
    expect(turns.single.span.end, const Duration(milliseconds: 1500));
  });
}
