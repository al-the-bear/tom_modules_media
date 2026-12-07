/// The check: every fixture through every kind of analysis, read by the
/// platform's own decoders (`tom_media_extract_platform`), each result held
/// to the bound the design measured (§ 14.2 of the audio/video research):
///
/// - loudness by `tom_media_analysis_dart` within 0.4 LU (integrated and
///   largest short-term) and 0.5 LU (range) of FFmpeg's references, the
///   tones at -23.0 LUFS within 0.1; the stereo fixtures measured in
///   stereo;
/// - speech stretches by F1 over 10 ms frames, each fixture's bound the
///   design's measurement less 0.03, and nothing in the music;
/// - who speaks when by diarization error rate (no collar), each fixture's
///   bound the measurement plus 3 points; told the number of speakers,
///   `en_dialogue` finds exactly two;
/// - sound events: the obvious class first (Speech, Music, Sine wave;
///   Speech in the first two where noise is mixed in), unavailable in the
///   browser with the reason;
/// - with a transcript (`TRANSCRIPT=true`): Whisper base's segments joined
///   with the turns, the share carrying the marked speaker.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show rootBundle;
import 'package:tom_media_analysis_dart/tom_media_analysis_dart.dart'
    show DartSignalAnalyzer;
import 'package:tom_media_analysis_sherpa/tom_media_analysis_sherpa.dart';
import 'package:tom_media_extract_platform/tom_media_extract_platform.dart'
    show PlatformMediaExtractor;
import 'package:tom_media_transcribe_sherpa/tom_media_transcribe_sherpa.dart'
    show SherpaSpeechModels, SherpaTranscriber;

import 'store.dart';

/// The fixtures (`assets/fixtures/`): the media probe's speech (FLEURS and
/// LibriSpeech, mono) and music (generated, mono), and two stereo ones
/// (`tool/make_stereo_fixtures.py`).
const List<String> speechFixtures = [
  'en_clean',
  'en_noisy',
  'en_two',
  'en_dialogue',
  'de_clean',
  'de_noisy',
  'de_two',
];
const List<String> musicFixtures = [
  'm090_a_minor',
  'm120_c_major',
  'm140_e_major',
  'tone_1k',
];
const List<String> stereoFixtures = ['stereo_tone', 'stereo_split'];
const List<String> fixtures = [
  ...speechFixtures,
  ...musicFixtures,
  ...stereoFixtures,
];

/// The lowest F1 of the speech stretches allowed per fixture: § 14.2's
/// measurement less 0.03.
const Map<String, double> f1Bounds = {
  'en_clean': 0.89,
  'en_noisy': 0.90,
  'en_two': 0.91,
  'en_dialogue': 0.94,
  'de_clean': 0.95,
  'de_noisy': 0.91,
  'de_two': 0.94,
};

/// The highest diarization error rate allowed per fixture: § 14.2's
/// measurement plus 3 points. The noisy fixtures are not separated (the
/// design measured them without).
const Map<String, double> derBounds = {
  'en_clean': 0.54,
  'en_two': 0.23,
  'en_dialogue': 0.34,
  'de_clean': 0.48,
  'de_two': 0.46,
};

/// The bounds of the loudness, in LU.
const double integratedBound = 0.4;
const double shortTermBound = 0.4;
const double rangeBound = 0.5;
const double toneBound = 0.1;

typedef Marked = ({double start, double end, String speaker});

final class AnalysisCheck {
  final Map<String, Object?> report = {};
  final List<String> failures = [];
}

/// The fixture's channels: two for the stereo ones.
int channelsOf(String fixture) => fixture.startsWith('stereo') ? 2 : 1;

Future<MediaSource> fixtureSource(String fixture) async {
  final ByteData data = await rootBundle.load('assets/fixtures/$fixture.flac');
  return MediaSource.bytes(
    data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    name: '$fixture.flac',
  );
}

Future<Map<String, Object?>> fixtureTruth(String fixture) async =>
    (jsonDecode(await rootBundle.loadString('assets/fixtures/$fixture.json'))
            as Map<Object?, Object?>)
        .cast<String, Object?>();

/// A fixture's sound at 16 kHz mono, collected.
Future<Float32List> speechSamples(
  PlatformMediaExtractor extractor,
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
Stream<AudioChunk> chunked(Float32List samples) async* {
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

/// Frame-level agreement (10 ms frames) of [found] with [marked]:
/// precision, recall and their F1.
({double precision, double recall, double f1}) spanAgreement(
  List<TimeSpan> found,
  List<(double, double)> marked,
  double seconds,
) {
  final int n = (seconds * 100).ceil();
  final Uint8List a = Uint8List(n);
  final Uint8List b = Uint8List(n);
  void fill(Uint8List into, Iterable<(double, double)> spans) {
    for (final (double from, double to) in spans) {
      for (int i = (from * 100).floor(); i < (to * 100).ceil(); i++) {
        if (i >= 0 && i < n) into[i] = 1;
      }
    }
  }

  fill(a, [
    for (final TimeSpan s in found) (_seconds(s.start), _seconds(s.end)),
  ]);
  fill(b, marked);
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
  final double p = both + onlyFound == 0 ? 0 : both / (both + onlyFound);
  final double r = both + onlyMarked == 0 ? 0 : both / (both + onlyMarked);
  return (precision: p, recall: r, f1: p + r == 0 ? 0 : 2 * p * r / (p + r));
}

/// The diarization error rate over 10 ms frames, without a collar: missed
/// speech, false alarm and wrong speaker over the marked speech; found
/// speakers mapped to marked ones by largest overlap (§ 14.2's measure).
({double der, int found, Map<String, String> mapping}) diarizationError(
  List<SpeakerTurn> turns,
  List<Marked> marked,
  List<(double, double)> speech,
  double seconds,
) {
  final int n = (seconds * 100).ceil();
  final List<String?> truth = List<String?>.filled(n, null);
  for (final (double from, double to) in speech) {
    for (int i = (from * 100).floor(); i < (to * 100).ceil(); i++) {
      if (i < 0 || i >= n) continue;
      for (final Marked m in marked) {
        if (i >= m.start * 100 && i < m.end * 100) truth[i] = m.speaker;
      }
    }
  }
  final List<String?> hyp = List<String?>.filled(n, null);
  for (final SpeakerTurn t in turns) {
    for (
      int i = (_seconds(t.span.start) * 100).floor();
      i < (_seconds(t.span.end) * 100).ceil();
      i++
    ) {
      if (i >= 0 && i < n) hyp[i] = t.speaker;
    }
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
  return (
    der: frames == 0 ? 0 : errors / frames,
    found: {for (final SpeakerTurn t in turns) t.speaker}.length,
    mapping: mapping,
  );
}

/// The marked stretches of speech, `[start, end]` in seconds.
List<(double, double)> speechMarks(Map<String, Object?> truth) => [
  for (final List<Object?> s
      in ((truth['speech'] as List<Object?>?) ?? const [])
          .cast<List<Object?>>())
    ((s[0]! as num).toDouble(), (s[1]! as num).toDouble()),
];

List<Marked> sentenceMarks(Map<String, Object?> truth) => [
  for (final Map<Object?, Object?> s
      in ((truth['sentences'] as List<Object?>?) ?? const [])
          .cast<Map<Object?, Object?>>())
    (
      start: (s['start']! as num).toDouble(),
      end: (s['end']! as num).toDouble(),
      speaker: (s['voice'] ?? s['speaker'])! as String,
    ),
];

/// Runs the check. [transcript] also joins Whisper base's transcript with
/// the turns of `en_two` and `en_dialogue`; [mirror] is where the models
/// come from instead of sherpa-onnx's release; [log] is told each result
/// as it comes.
Future<AnalysisCheck> runAnalysisCheck({
  Uri? mirror,
  bool transcript = false,
  int threads = 2,
  void Function(String line)? log,
}) async {
  final AnalysisCheck check = AnalysisCheck();
  final PlatformMediaExtractor extractor = PlatformMediaExtractor();
  final MediaModelStore store = await exampleModelStore(mirror: mirror);
  final SherpaEngine engine = await SherpaEngine.start(threads: threads);
  check.report['engine'] = {'runsIn': engine.runsIn, 'threads': engine.threads};
  final Stopwatch clock = Stopwatch()..start();
  final SherpaSpeechDetector detector = await SherpaSpeechDetector.open(
    await store.fetch(sileroVad),
    engine: engine,
  );
  final SherpaSpeakerAnalyzer speakers = await SherpaSpeakerAnalyzer.open(
    segmentation: await store.fetch(SherpaAnalysisModels.speakerSegmentation),
    embedding: await store.fetch(SherpaAnalysisModels.speakerEmbedding),
    engine: engine,
  );
  SherpaSoundEventAnalyzer? events;
  final MediaCapability tagging;
  if (engine.tagsSoundEvents) {
    events = SherpaSoundEventAnalyzer(
      await store.fetch(SherpaAnalysisModels.cedMini),
      engine: engine,
    );
    tagging = await events.capabilities();
  } else {
    tagging = await SherpaSoundEventAnalyzer(
      LocalModel(SherpaAnalysisModels.cedMini, (String p) => p),
      engine: engine,
    ).capabilities();
  }
  check.report['fetchMs'] = clock.elapsedMilliseconds;
  check.report['soundEvents'] = tagging.toJson();
  if (kIsWeb) {
    if (tagging.available || !(tagging.reason ?? '').contains('WebAssembly')) {
      check.failures.add('sound events in the browser: ${tagging.toJson()}');
    }
  } else if (!tagging.available) {
    check.failures.add('sound events unavailable: ${tagging.reason}');
  }
  SherpaTranscriber? transcriber;
  if (transcript) {
    transcriber = await SherpaTranscriber.open(
      await store.fetch(SherpaSpeechModels.whisperBase),
      vad: await store.fetch(sileroVad),
      engine: engine,
    );
  }
  int joinedRight = 0;
  int joinedAll = 0;

  for (final String fixture in fixtures) {
    final Map<String, Object?> out = {};
    check.report[fixture] = out;
    final Map<String, Object?> truth = await fixtureTruth(fixture);
    final MediaSource source = await fixtureSource(fixture);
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
          format: PcmFormat(sampleRate: 48000, channels: channelsOf(fixture)),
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
      if (di.abs() > (tone ? toneBound : integratedBound)) {
        fail('integrated loudness ${_round(di, 2)} LU off');
      }
      if (ds.abs() > (tone ? toneBound : shortTermBound)) {
        fail('short-term loudness ${_round(ds, 2)} LU off');
      }
      if (dr.abs() > rangeBound) fail('loudness range ${_round(dr, 2)} LU off');
      final double seconds = (truth['seconds'] as num?)?.toDouble() ?? 0;
      if (seconds > 0 && (_seconds(a.duration) - seconds).abs() > 0.1) {
        fail('read ${_seconds(a.duration)} s of $seconds s');
      }
    });
    if (stereoFixtures.contains(fixture)) {
      log?.call('$fixture $out');
      continue;
    }

    final Float32List samples = await speechSamples(extractor, source);
    final double seconds = samples.length / 16000;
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
    final List<(double, double)> marks = speechMarks(truth);

    await step('speech', () async {
      final List<TimeSpan> found = await detector.detect(chunked(samples));
      final double total = found.fold<double>(
        0,
        (double s, TimeSpan t) => s + _seconds(t.end - t.start),
      );
      if (speechFixtures.contains(fixture)) {
        final agreement = spanAgreement(found, marks, seconds);
        out['speech'] = {
          'stretches': found.length,
          'f1': _round(agreement.f1, 3),
          'precision': _round(agreement.precision, 3),
          'recall': _round(agreement.recall, 3),
          'bound': f1Bounds[fixture],
        };
        if (agreement.f1 < f1Bounds[fixture]!) {
          fail(
            'speech F1 ${_round(agreement.f1, 3)} below ${f1Bounds[fixture]}',
          );
        }
      } else {
        out['speech'] = {
          'stretches': found.length,
          'seconds': _round(total, 2),
        };
        if (total > 1) fail('$total s of speech found in music');
      }
    });

    final double? derBound = derBounds[fixture];
    List<SpeakerTurn> turns = const [];
    if (derBound != null) {
      await step('speakers', () async {
        turns = await speakers.separate(chunked(samples));
        final List<Marked> marked = sentenceMarks(truth);
        final error = diarizationError(turns, marked, marks, seconds);
        final Map<String, Object?> result = {
          'turns': turns.length,
          'found': error.found,
          'marked': {for (final Marked m in marked) m.speaker}.length,
          'der': _round(error.der, 3),
          'bound': derBound,
        };
        out['speakers'] = result;
        if (error.der > derBound) {
          fail('DER ${_round(error.der, 3)} above $derBound');
        }
        if (fixture == 'en_dialogue') {
          final List<SpeakerTurn> told = await speakers.separate(
            chunked(samples),
            speakers: 2,
          );
          final toldError = diarizationError(told, marked, marks, seconds);
          result['told2'] = {
            'found': toldError.found,
            'der': _round(toldError.der, 3),
          };
          if (toldError.found != 2 || toldError.der > derBound) {
            fail('told two speakers: ${result['told2']}');
          }
        }
        if (transcriber != null &&
            (fixture == 'en_two' || fixture == 'en_dialogue')) {
          final MediaTranscript joined = (await transcriber.transcribe(
            chunked(samples),
            language: 'en',
          )).withSpeakers(turns);
          int right = 0;
          for (final TranscriptSegment s in joined.segments) {
            final double middle = (_seconds(s.start) + _seconds(s.end)) / 2;
            String? truthSpeaker;
            for (final Marked m in marked) {
              if (middle >= m.start && middle < m.end) truthSpeaker = m.speaker;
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
        final List<SoundEvent> top = await events!.tag(chunked(samples));
        out['events'] = [
          for (final SoundEvent e in top)
            {'name': e.name, 'p': _round(e.probability, 3)},
        ];
        final List<String> names = [for (final SoundEvent e in top) e.name];
        final String expected = speechFixtures.contains(fixture)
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
    if (share < joinBound) {
      check.failures.add(
        'joined transcript: $joinedRight of $joinedAll segments right',
      );
    }
  }
  check.report['licences'] = [
    for (final ModelLicence l in await store.licences())
      '${l.id}: ${l.licence}',
  ];
  await transcriber?.dispose();
  await events?.dispose();
  await speakers.dispose();
  await detector.dispose();
  await engine.dispose();
  return check;
}

/// The lowest share of joined transcript segments carrying the marked
/// speaker: § 14.2 measured 67 % (32 of 48).
const double joinBound = 0.55;
