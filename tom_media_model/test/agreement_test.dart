import 'package:test/test.dart';
import 'package:tom_media_model/tom_media_model.dart';

TimeSpan span(int fromMs, int toMs) =>
    TimeSpan(Duration(milliseconds: fromMs), Duration(milliseconds: toMs));

SpeakerTurn turn(String speaker, int fromMs, int toMs) =>
    SpeakerTurn(span: span(fromMs, toMs), speaker: speaker);

void main() {
  group('wordErrorRate', () {
    test('is 0 for the same words, whatever the case and punctuation', () {
      expect(
        wordErrorRate(
          'It is fifth, in four years.',
          'it is FIFTH in four years',
        ),
        0,
      );
    });

    test(
      'counts substitutions, deletions and insertions over the reference',
      () {
        // one substitution (cat → hat), one deletion (the), one insertion (big)
        expect(
          wordErrorRate('the cat sat on the mat', 'hat sat on big the mat'),
          0.5,
        );
      },
    );

    test('keeps apostrophes inside a word and drops quoting ones', () {
      expect(comparableWords("Martelly's 'fifth' CEP"), [
        "martelly's",
        'fifth',
        'cep',
      ]);
      expect(wordErrorRate("Martelly's fifth", "'martelly's' fifth"), 0);
    });

    test('is 0 for a reference without words', () {
      expect(wordErrorRate('', 'anything'), 0);
    });
  });

  group('spanAgreement', () {
    test('is complete for the same stretches', () {
      final SpanAgreement a = spanAgreement(
        [span(0, 1000)],
        [span(0, 1000)],
        const Duration(seconds: 2),
      );
      expect(a.precision, 1);
      expect(a.recall, 1);
      expect(a.f1, 1);
    });

    test('counts time found but not marked, and marked but not found', () {
      final SpanAgreement a = spanAgreement(
        [span(0, 1000)],
        [span(500, 2500)],
        const Duration(seconds: 3),
      );
      expect(a.precision, closeTo(0.5, 1e-9));
      expect(a.recall, closeTo(0.25, 1e-9));
      expect(a.f1, closeTo(1 / 3, 1e-9));
    });

    test('is 0 when nothing is found', () {
      expect(
        spanAgreement([], [span(0, 1000)], const Duration(seconds: 1)).f1,
        0,
      );
    });
  });

  group('diarizationError', () {
    final List<SpeakerTurn> marked = [
      turn('anna', 0, 1000),
      turn('ben', 1000, 2000),
    ];
    final List<TimeSpan> speech = [span(0, 2000)];

    test('is 0 for the same turns under other labels', () {
      final DiarizationError e = diarizationError(
        [turn('S1', 0, 1000), turn('S2', 1000, 2000)],
        marked,
        speech,
        const Duration(seconds: 2),
      );
      expect(e.rate, 0);
      expect(e.speakersFound, 2);
      expect(e.mapping, {'S1': 'anna', 'S2': 'ben'});
    });

    test('counts a wrong speaker, missed speech and a false alarm', () {
      final DiarizationError e = diarizationError(
        // S1 speaks for both (ben's second wrong), nobody in 1.5–2 s (missed),
        // S1 in the silence after (false alarm, 0.5 s)
        [turn('S1', 0, 1500), turn('S1', 2000, 2500)],
        marked,
        speech,
        const Duration(seconds: 3),
      );
      expect(e.speakersFound, 1);
      // 0.5 s wrong + 0.5 s missed + 0.5 s false alarm over 2 s of speech
      expect(e.rate, closeTo(0.75, 1e-9));
    });

    test('counts only the marked turns inside the speech', () {
      final DiarizationError e = diarizationError(
        [turn('S1', 0, 500)],
        marked,
        [span(0, 500)],
        const Duration(seconds: 2),
      );
      expect(e.rate, 0);
    });
  });
}
