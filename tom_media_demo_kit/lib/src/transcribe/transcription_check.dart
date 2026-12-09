import 'package:tom_media_analysis/tom_media_analysis.dart'
    show MediaSpeakerAnalyzer;
import 'package:tom_media_transcribe/tom_media_transcribe.dart';

import '../report.dart';
import 'fixture_transcription.dart';
import 'named_transcriber.dart';
import 'speech_fixture.dart';

/// The speaker separation the transcription check may add: who speaks when
/// in a fixture of several voices, held to a lowest number of turns and of
/// voices.
///
/// The analyzer is the host's (`tom_media_analysis_sherpa`'s, for one), so
/// the kit takes it through [open], called only when the check gets there:
/// its models are fetched after the transcribers'.
final class SpeakerSeparationCheck {
  const SpeakerSeparationCheck({
    required this.open,
    this.fixture = SpeechFixture.enTwo,
    this.minTurns = 6,
    this.minVoices = 2,
  });

  /// Opens the analyzer; the check disposes it.
  final Future<MediaSpeakerAnalyzer> Function() open;

  /// The fixture separated; [SpeechFixture.enTwo] has six voices, each
  /// sentence read by someone else.
  final SpeechFixture fixture;

  /// The fewest turns that pass.
  final int minTurns;

  /// The fewest distinct voices that pass: a clustering without the number
  /// of speakers undercounts similar voices, so this is lower than the
  /// voices there are.
  final int minVoices;
}

/// What [runTranscriptionCheck] found: the figures per transcriber under
/// its name (and `speakers` for the speaker separation, after what the
/// host put in `about`), and every bound missed.
///
/// Both are open for the host to add to: the model licences once the
/// models are fetched, a transcriber it could not make.
final class TranscriptionCheckResult implements DemoCheckResult {
  @override
  final Map<String, Object?> report = {};

  @override
  final List<String> failures = [];

  /// The figures of the transcriber called [name]: per fixture name its
  /// word error rate and bound, its work per second of sound, segments,
  /// timed words and language (or the error it failed with), plus what
  /// opening reported. Null when no transcriber of that name ran.
  Map<String, Object?>? figuresOf(String name) =>
      (report[name] as Map<Object?, Object?>?)?.cast<String, Object?>();
}

/// Transcribes the speech fixtures with each of [transcribers] and holds
/// every word error rate to the transcriber's bound
/// ([NamedTranscriber.werBounds]; the fixtures without a bound are left
/// out), measuring the work per second of sound.
///
/// A transcriber that detects the language is also told the language of
/// [toldFixture] and held to that fixture's bound and to the language told
/// (Whisper base takes noisy German for French when it detects the
/// language itself). [speakers], when given, adds the speaker separation.
/// [about] is written at the top of the report (the engine's threads, ...).
/// [log] is told each result as it comes. A transcriber that does not open
/// or a fixture that fails is a failure, not an exception: the check goes
/// on with the next.
Future<TranscriptionCheckResult> runTranscriptionCheck({
  required List<NamedTranscriber> transcribers,
  SpeakerSeparationCheck? speakers,
  SpeechFixture toldFixture = SpeechFixture.deNoisy,
  Map<String, Object?> about = const {},
  void Function(String line)? log,
}) async {
  final TranscriptionCheckResult check = TranscriptionCheckResult();
  check.report.addAll(about);
  for (final NamedTranscriber named in transcribers) {
    check.report[named.name] = await _checkTranscriber(
      named,
      toldFixture,
      check.failures,
      log,
    );
  }
  if (speakers != null) {
    final Object entry = await _checkSpeakers(speakers, check.failures);
    check.report['speakers'] = entry;
    log?.call('speakers ${speakers.fixture} $entry');
  }
  return check;
}

Future<Map<String, Object?>> _checkTranscriber(
  NamedTranscriber named,
  SpeechFixture toldFixture,
  List<String> failures,
  void Function(String line)? log,
) async {
  final String name = named.name;
  final Map<String, Object?> figures = {};
  final List<SpeechFixture> fixtures = [
    for (final SpeechFixture f in SpeechFixture.all)
      if (named.werBounds.containsKey(f.name)) f,
  ];

  MediaTranscriber? shared;
  if (!named.opensPerLanguage) {
    try {
      shared = await _open(named, null, figures, log);
    } on Object catch (e) {
      figures['error'] = '$e';
      failures.add('$name: $e');
      return figures;
    }
  }
  try {
    for (final SpeechFixture fixture in fixtures) {
      final int bound = named.werBounds[fixture.name]!;
      MediaTranscriber? own;
      try {
        final MediaTranscriber transcriber =
            shared ?? (own = await _open(named, fixture.language, null, log));
        final FixtureTranscription done = await transcribeFixture(
          transcriber,
          fixture,
        );
        final Map<String, Object?> result = _withBound(done.toReport(), bound);
        figures[fixture.name] = result;
        log?.call('$name $fixture $result');
        if (done.wordErrorRate * 100 > bound) {
          failures.add('$name $fixture: WER ${result['wer']} % above $bound %');
        }
        if (done.transcript.segments.isEmpty) {
          failures.add('$name $fixture: no segments');
        }
      } on Object catch (e) {
        figures[fixture.name] = '$e';
        failures.add('$name $fixture: $e');
      } finally {
        await own?.dispose();
      }
    }
    final int? toldBound = named.werBounds[toldFixture.name];
    if (shared != null &&
        shared.description.detectsLanguage &&
        toldBound != null) {
      final String told = toldFixture.language.split('-').first;
      final String key = '$toldFixture told $told';
      try {
        final FixtureTranscription done = await transcribeFixture(
          shared,
          toldFixture,
          language: toldFixture.language,
        );
        final Map<String, Object?> result = {
          'wer': done.toReport()['wer'],
          'bound': toldBound,
          'language': done.transcript.language,
        };
        figures[key] = result;
        log?.call('$name $key $result');
        if (done.transcript.language != told ||
            done.wordErrorRate * 100 > toldBound) {
          failures.add('$name $key: $result');
        }
      } on Object catch (e) {
        figures[key] = '$e';
        failures.add('$name $key: $e');
      }
    }
    if (named.holdsWordTimes &&
        figures.values.whereType<Map<String, Object?>>().every(
          (Map<String, Object?> m) => (m['words'] ?? 0) == 0,
        )) {
      failures.add('$name gave no word times');
    }
  } finally {
    await shared?.dispose();
  }
  return figures;
}

/// Opens [named] for [language] and asks whether it can work here; the
/// time it took and the opener's own figures go into [figures].
Future<MediaTranscriber> _open(
  NamedTranscriber named,
  String? language,
  Map<String, Object?>? figures,
  void Function(String line)? log,
) async {
  // A download's progress in tenths, so a model of hundreds of megabytes
  // shows that it moves without a line per chunk.
  final Map<String, int> tenths = {};
  final TranscriberSetup setup = TranscriberSetup(
    language: language,
    log: log,
    onProgress: log == null
        ? null
        : (String note, double? fraction) {
            if (fraction == null) {
              if (tenths[note] == null) {
                tenths[note] = -1;
                log(note);
              }
              return;
            }
            final int tenth = (fraction * 10).floor();
            if (tenth > (tenths[note] ?? -1)) {
              tenths[note] = tenth;
              log('$note: ${tenth * 10} %');
            }
          },
  );
  final Stopwatch clock = Stopwatch()..start();
  final MediaTranscriber transcriber = await named.open(setup);
  figures?['openMs'] = clock.elapsedMilliseconds;
  figures?.addAll(setup.figures);
  final MediaCapability can = await transcriber.capabilities();
  if (!can.available) {
    await transcriber.dispose();
    throw MediaUnavailable(can.reason ?? 'unavailable');
  }
  return transcriber;
}

Map<String, Object?> _withBound(Map<String, Object?> figures, int bound) => {
  'wer': figures['wer'],
  'bound': bound,
  for (final MapEntry<String, Object?> e in figures.entries)
    if (e.key != 'wer') e.key: e.value,
};

Future<Object> _checkSpeakers(
  SpeakerSeparationCheck speakers,
  List<String> failures,
) async {
  final SpeechFixture fixture = speakers.fixture;
  try {
    final MediaSpeakerAnalyzer analyzer = await speakers.open();
    final List<SpeakerTurn> turns;
    try {
      turns = await analyzer.separate(speechChunks(await fixture.samples()));
    } finally {
      await analyzer.dispose();
    }
    final int voices = {for (final SpeakerTurn t in turns) t.speaker}.length;
    final Map<String, Object?> entry = {
      'turns': turns.length,
      'voices': voices,
    };
    if (turns.length < speakers.minTurns || voices < speakers.minVoices) {
      failures.add('speakers $fixture: $entry');
    }
    return entry;
  } on Object catch (e) {
    failures.add('speakers $fixture: $e');
    return '$e';
  }
}
