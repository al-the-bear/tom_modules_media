/// The analysis check: every fixture through every kind of analysis, read
/// by the host's extractor, each result held to the bound the design
/// measured (`media_measurements.md` §7):
///
/// - loudness by `tom_media_analysis_dart` within 0.4 LU (integrated and
///   largest short-term) and 0.5 LU (range) of FFmpeg's references, the
///   tones at -23.0 LUFS within 0.1; the stereo fixtures measured in
///   stereo;
/// - tempo and key by the host's music analyzer: the generated music at the
///   tempo it was made with (either candidate within 4 %) and in its key
///   (the first or the second candidate), and no key in the speech;
/// - speech stretches by F1 over 10 ms frames, each fixture's bound the
///   design's measurement less 0.03, and nothing in the music;
/// - who speaks when by diarization error rate (no collar), each fixture's
///   bound the measurement plus 3 points; told the number of speakers,
///   `en_dialogue` finds exactly two;
/// - sound events: the obvious class first (Speech, Music, Sine wave;
///   Speech in the first two where noise is mixed in), or unavailable for
///   the reason the host expects;
/// - with a transcript: the transcriber's segments joined with the turns,
///   the share carrying the marked speaker.
///
/// The models come through [AnalysisModels], so the check holds whichever
/// implementation the host opens to the same bounds.
library;

// Section references: media_measurements.md

import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:tom_media_analysis/tom_media_analysis.dart';
import 'package:tom_media_analysis_dart/tom_media_analysis_dart.dart'
    show DartSignalAnalyzer;
import 'package:tom_media_extract/tom_media_extract.dart' show MediaExtractor;
import 'package:tom_media_transcribe/tom_media_transcribe.dart'
    show MediaTranscriber;

import '../report.dart';
import 'fixtures.dart';
import 'models.dart';
import 'music.dart';

/// The bounds the check holds the analysis to (`media_measurements.md` §7).
abstract final class AnalysisBounds {
  /// The lowest F1 of the speech stretches allowed per fixture: §7's
  /// measurement less 0.03.
  static const Map<String, double> speechF1 = {
    'en_clean': 0.89,
    'en_noisy': 0.90,
    'en_two': 0.91,
    'en_dialogue': 0.94,
    'de_clean': 0.95,
    'de_noisy': 0.91,
    'de_two': 0.94,
  };

  /// The highest diarization error rate allowed per fixture: §7's
  /// measurement plus 3 points. The noisy fixtures are not separated (the
  /// design measured them without).
  static const Map<String, double> diarizationError = {
    'en_clean': 0.54,
    'en_two': 0.23,
    'en_dialogue': 0.34,
    'de_clean': 0.48,
    'de_two': 0.46,
  };

  /// The largest difference from FFmpeg's integrated loudness, in LU.
  static const double integrated = 0.4;

  /// The largest difference from FFmpeg's largest short-term loudness.
  static const double shortTerm = 0.4;

  /// The largest difference from FFmpeg's loudness range.
  static const double range = 0.5;

  /// The largest difference for the tones, integrated and short-term.
  static const double tone = 0.1;

  /// The lowest share of joined transcript segments carrying the marked
  /// speaker: §7 measured 67 % (32 of 48).
  static const double joined = 0.55;
}

/// What the analysis check found: a report per fixture (under its name,
/// with the engine, the time the models took to open, the sound events'
/// capability, the joined transcript and the models' licences beside them),
/// and one line per bound missed.
final class AnalysisCheck implements DemoCheckResult {
  @override
  final Map<String, Object?> report = {};
  @override
  final List<String> failures = [];
}

/// Runs the analysis check: [extractor] decodes the fixtures, [openModels]
/// opens the analyzers that work with models, [musicAnalyzer] makes the
/// tempo and key analyzer.
///
/// [transcript] also joins a transcript with the turns of `en_two` and
/// `en_dialogue` (the models are then opened with a transcriber).
/// [soundEventsUnavailableBecause] is null where sound events must work;
/// where the host knows they cannot (sherpa-onnx in the browser), the text
/// their unavailability's reason must contain, so an accidental failure is
/// not taken for the known one. [log] is told each fixture's results as
/// they come.
Future<AnalysisCheck> runAnalysisCheck(
  MediaExtractor extractor, {
  required AnalysisModelsOpener openModels,
  required MusicAnalyzerFactory musicAnalyzer,
  bool transcript = false,
  String? soundEventsUnavailableBecause,
  void Function(String line)? log,
}) async {
  final AnalysisCheck check = AnalysisCheck();
  final Stopwatch clock = Stopwatch()..start();
  final AnalysisModels models = await openModels(transcriber: transcript);
  check.report['engine'] = models.engine;
  final MediaCapability tagging = await models.soundEvents.capabilities();
  check.report['fetchMs'] = clock.elapsedMilliseconds;
  check.report['soundEvents'] = tagging.toJson();
  final MediaSoundEventAnalyzer? events = tagging.available
      ? models.soundEvents
      : null;
  if (soundEventsUnavailableBecause != null) {
    if (tagging.available ||
        !(tagging.reason ?? '').contains(soundEventsUnavailableBecause)) {
      check.failures.add(
        'sound events where unavailable ($soundEventsUnavailableBecause) '
        'was expected: ${tagging.toJson()}',
      );
    }
  } else if (!tagging.available) {
    check.failures.add('sound events unavailable: ${tagging.reason}');
  }
  final MediaTranscriber? transcriber = transcript ? models.transcriber : null;
  if (transcript && transcriber == null) {
    check.failures.add('a transcript was asked for, but no transcriber');
  }
  int joinedRight = 0;
  int joinedAll = 0;

  for (final String fixture in AnalysisFixtures.all) {
    final Map<String, Object?> out = {};
    check.report[fixture] = out;
    final Map<String, Object?> truth = await AnalysisFixtures.truth(fixture);
    final MediaSource source = await AnalysisFixtures.source(fixture);
    void fail(String what) => check.failures.add('$fixture: $what');
    Future<void> step(String name, Future<void> Function() body) async {
      final Stopwatch watch = Stopwatch()..start();
      try {
        await body();
      } on Object catch (error) {
        out[name] = 'failed: $error';
        fail('$name: $error');
      }
      out['${name}Ms'] = watch.elapsedMilliseconds;
    }

    // Loudness, at 48 kHz in the fixture's channels.
    await step('levels', () async {
      final AudioAnalysis a = await DartSignalAnalyzer().analyze(
        extractor.audio(
          source,
          format: PcmFormat(
            sampleRate: 48000,
            channels: AnalysisFixtures.channelsOf(fixture),
          ),
        ),
      );
      final Map<String, Object?> ref =
          (truth['loudness']! as Map<Object?, Object?>).cast<String, Object?>();
      double diff(double? v, String key) =>
          v == null ? double.infinity : v - (ref[key]! as num).toDouble();
      final double di = diff(a.loudness.integrated, 'integratedLufs');
      final double ds = diff(a.loudness.shortTermMax, 'shortTermMaxLufs');
      final double dr = diff(a.loudness.range, 'rangeLu');
      out['levels'] = {
        'seconds': _round(_seconds(a.duration), 2),
        'integrated': _round(a.loudness.integrated ?? 0, 2),
        'integratedError': _round(di, 2),
        'shortTermMaxError': _round(ds, 2),
        'rangeError': _round(dr, 2),
        'truePeak': _round(a.truePeakDbtp ?? 0, 2),
        'waveform': a.waveform!.length,
        'spectrogram': a.spectrogram!.columns.length,
      };
      final bool tone = fixture.contains('tone');
      if (di.abs() > (tone ? AnalysisBounds.tone : AnalysisBounds.integrated)) {
        fail('integrated loudness ${_round(di, 2)} LU off');
      }
      if (ds.abs() > (tone ? AnalysisBounds.tone : AnalysisBounds.shortTerm)) {
        fail('short-term loudness ${_round(ds, 2)} LU off');
      }
      if (dr.abs() > AnalysisBounds.range) {
        fail('loudness range ${_round(dr, 2)} LU off');
      }
      final double seconds = (truth['seconds'] as num?)?.toDouble() ?? 0;
      if (seconds > 0 && (_seconds(a.duration) - seconds).abs() > 0.1) {
        fail('read ${_seconds(a.duration)} s of $seconds s');
      }
    });
    // Tempo and key, from the same sound.
    await step('music', () async {
      final MediaMusicAnalyzer analyzer = musicAnalyzer();
      final MusicAnalysis music;
      try {
        music = await analyzer.analyze(
          extractor.audio(
            source,
            format: PcmFormat(
              sampleRate: 48000,
              channels: AnalysisFixtures.channelsOf(fixture),
            ),
          ),
        );
      } finally {
        await analyzer.dispose();
      }
      out['music'] = musicFigures(music);
      musicMisses(
        music,
        truth,
        expectNoKey: AnalysisFixtures.speech.contains(fixture),
      ).forEach(fail);
    });
    if (AnalysisFixtures.stereo.contains(fixture)) {
      log?.call('$fixture $out');
      continue;
    }

    final Float32List samples = await _speechSamples(extractor, source);
    final Duration length = PcmFormat.speech.durationOf(samples.length);
    // The extraction must give numbers: the models abort on anything else.
    final List<int> nonFinite = [
      for (int i = 0; i < samples.length; i++)
        if (!samples[i].isFinite) i,
    ];
    if (nonFinite.isNotEmpty) {
      out['nonFinite'] = {
        'count': nonFinite.length,
        'first': nonFinite.take(5).toList(),
        'of': samples.length,
      };
      fail(
        '${nonFinite.length} samples are not numbers, from ${nonFinite.first}',
      );
      log?.call('$fixture $out');
      continue;
    }
    final List<TimeSpan> marks = _speechMarks(truth);

    await step('speech', () async {
      final List<TimeSpan> found = await models.speech.detect(
        _chunked(samples),
      );
      final double total = found.fold<double>(
        0,
        (double s, TimeSpan t) => s + _seconds(t.end - t.start),
      );
      if (AnalysisFixtures.speech.contains(fixture)) {
        final double bound = AnalysisBounds.speechF1[fixture]!;
        final SpanAgreement agreement = spanAgreement(found, marks, length);
        out['speech'] = {
          'stretches': found.length,
          'f1': _round(agreement.f1, 3),
          'precision': _round(agreement.precision, 3),
          'recall': _round(agreement.recall, 3),
          'bound': bound,
        };
        if (agreement.f1 < bound) {
          fail('speech F1 ${_round(agreement.f1, 3)} below $bound');
        }
      } else {
        out['speech'] = {
          'stretches': found.length,
          'seconds': _round(total, 2),
        };
        if (total > 1) fail('$total s of speech found in music');
      }
    });

    final double? derBound = AnalysisBounds.diarizationError[fixture];
    if (derBound != null) {
      await step('speakers', () async {
        final List<SpeakerTurn> turns = await models.speakers.separate(
          _chunked(samples),
        );
        final List<SpeakerTurn> marked = AnalysisFixtures.speakerTurns(truth);
        final DiarizationError error = diarizationError(
          turns,
          marked,
          marks,
          length,
        );
        final Map<String, Object?> result = {
          'turns': turns.length,
          'found': error.speakersFound,
          'marked': {for (final SpeakerTurn m in marked) m.speaker}.length,
          'der': _round(error.rate, 3),
          'bound': derBound,
        };
        out['speakers'] = result;
        if (error.rate > derBound) {
          fail('DER ${_round(error.rate, 3)} above $derBound');
        }
        if (fixture == 'en_dialogue') {
          final List<SpeakerTurn> told = await models.speakers.separate(
            _chunked(samples),
            speakers: 2,
          );
          final DiarizationError toldError = diarizationError(
            told,
            marked,
            marks,
            length,
          );
          result['told2'] = {
            'found': toldError.speakersFound,
            'der': _round(toldError.rate, 3),
          };
          if (toldError.speakersFound != 2 || toldError.rate > derBound) {
            fail('told two speakers: ${result['told2']}');
          }
        }
        if (transcriber != null &&
            (fixture == 'en_two' || fixture == 'en_dialogue')) {
          final MediaTranscript joined = (await transcriber.transcribe(
            _chunked(samples),
            language: 'en',
          )).withSpeakers(turns);
          int right = 0;
          for (final TranscriptSegment s in joined.segments) {
            final Duration middle = s.start + (s.end - s.start) ~/ 2;
            String? truthSpeaker;
            for (final SpeakerTurn m in marked) {
              if (middle >= m.span.start && middle < m.span.end) {
                truthSpeaker = m.speaker;
              }
            }
            if (s.speaker != null && error.mapping[s.speaker] == truthSpeaker) {
              right++;
            }
          }
          result['joined'] = {
            'segments': joined.segments.length,
            'right': right,
          };
          joinedRight += right;
          joinedAll += joined.segments.length;
        }
      });
    }

    if (events != null) {
      await step('events', () async {
        final List<SoundEvent> top = await events.tag(_chunked(samples));
        out['events'] = [
          for (final SoundEvent e in top)
            {'name': e.name, 'p': _round(e.probability, 3)},
        ];
        final List<String> names = [for (final SoundEvent e in top) e.name];
        final String expected = AnalysisFixtures.speech.contains(fixture)
            ? 'Speech'
            : fixture == 'tone_1k'
            ? 'Sine wave'
            : 'Music';
        final int within = fixture.endsWith('noisy') ? 2 : 1;
        if (!names.take(within).contains(expected)) {
          fail('sound events $names: $expected not in the first $within');
        }
      });
    }
    log?.call('$fixture $out');
  }
  if (joinedAll > 0) {
    final double share = joinedRight / joinedAll;
    check.report['joined'] = {
      'right': joinedRight,
      'segments': joinedAll,
      'share': _round(share, 3),
    };
    if (share < AnalysisBounds.joined) {
      check.failures.add(
        'joined transcript: $joinedRight of $joinedAll segments right',
      );
    }
  }
  final Future<List<String>> Function()? licences = models.licences;
  if (licences != null) check.report['licences'] = await licences();
  await models.dispose();
  return check;
}

/// A fixture's sound at 16 kHz mono, collected: every model is fed the
/// same samples, so a difference is the model's, not the decoding's.
Future<Float32List> _speechSamples(
  MediaExtractor extractor,
  MediaSource source,
) async {
  final List<Float32List> parts = [];
  await for (final AudioChunk c in extractor.audio(source)) {
    parts.add(c.samples);
  }
  final Float32List all = Float32List(
    parts.fold<int>(0, (int n, Float32List p) => n + p.length),
  );
  int at = 0;
  for (final Float32List p in parts) {
    all.setAll(at, p);
    at += p.length;
  }
  return all;
}

/// [samples] (16 kHz mono) in chunks of one second, as an extractor gives
/// them.
Stream<AudioChunk> _chunked(Float32List samples) async* {
  for (int at = 0; at < samples.length; at += 16000) {
    yield AudioChunk(
      format: PcmFormat.speech,
      samples: Float32List.sublistView(
        samples,
        at,
        math.min(samples.length, at + 16000),
      ),
      start: PcmFormat.speech.durationOf(at),
    );
  }
}

double _seconds(Duration d) => d.inMicroseconds / 1e6;

double _round(double v, int places) {
  final num f = math.pow(10, places);
  return (v * f).round() / f;
}

/// The marked stretches of speech.
List<TimeSpan> _speechMarks(Map<String, Object?> truth) => [
  for (final List<Object?> s
      in ((truth['speech'] as List<Object?>?) ?? const [])
          .cast<List<Object?>>())
    TimeSpan(_duration(s[0]! as num), _duration(s[1]! as num)),
];

Duration _duration(num seconds) =>
    Duration(microseconds: (seconds * 1e6).round());
