/// The check of the whole chain: the sample video `chain/speech_two.mp4`
/// (six FLEURS readers, men and women in turn, over a test picture) extracted,
/// transcribed by every engine the host offers, analysed, joined and
/// exported, each result held to a bound; optionally a fresh audio
/// recording put through extraction and analysis.
///
/// Every result is printed as `EXAMPLE_CHECK <step> <json>`, the failures
/// last as `EXAMPLE_CHECK_FAILURES <json list>`; the same lines go to the
/// host's check log ([ChainPlatform.openCheckLog]), for a run started as an
/// application (macOS asks for the Speech Recognition permission only of an
/// application started as one).
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:tom_media_capture/tom_media_capture.dart';

import '../analysis/music.dart';
import '../fixtures.dart';
import '../report.dart';
import 'chain.dart';
import 'platform.dart';

/// The word error rate (%) each engine is held to on the sample, by
/// [ChainEngine.id]: the bound of its measurements on the same passage
/// (`media_measurements.md` §5), the highest measured value plus 3
/// points. An engine not named here is reported without a bound.
const Map<String, int> chainWerBounds = {
  'sherpa:whisper-base-int8': 17,
  'sherpa:whisper-small-int8': 12,
  'sherpa:parakeet-tdt-0.6b-v3-int8': 22,
  'apple': 21,
  'android': 21,
};

/// The sample's loudness by FFmpeg's `ebur128` filter
/// (`media_measurements.md` §7), and how far the analysis may be from it.
const double chainReferenceIntegrated = -24.9;
const double chainReferenceRange = 9.0;
const double chainIntegratedBound = 0.5;
const double chainRangeBound = 1.0;

/// F1 of the speech stretches and DER of the speakers told there are two
/// (the bounds of the analysis check for the same passage).
const double chainSpeechF1Bound = 0.91;
const double chainDerBound = 0.23;

/// What the check runs: which models, whether it records, whether the
/// platforms' own recognizers take part. How the processors are made (a
/// mirror of the models, the engine's threads) is the host's.
final class ChainCheckSettings {
  const ChainCheckSettings({
    this.models = const ['whisper-base-int8', 'parakeet-tdt-0.6b-v3-int8'],
    this.record = false,
    this.platformRecognizers = true,
  });

  /// From the `--dart-define`s `MODELS` (comma-separated model ids),
  /// `RECORD` and `PLATFORM_RECOGNIZERS`.
  factory ChainCheckSettings.fromEnvironment() {
    const String models = String.fromEnvironment(
      'MODELS',
      defaultValue: 'whisper-base-int8,parakeet-tdt-0.6b-v3-int8',
    );
    return ChainCheckSettings(
      models: models.split(',').where((String m) => m.isNotEmpty).toList(),
      record: const bool.fromEnvironment('RECORD'),
      platformRecognizers: const bool.fromEnvironment(
        'PLATFORM_RECOGNIZERS',
        defaultValue: true,
      ),
    );
  }

  /// The ids of the models whose engines transcribe ([ChainModel.id]);
  /// the other engines with a model are left out.
  final List<String> models;

  /// Whether three seconds are recorded from the default microphone and put
  /// through extraction and analysis.
  final bool record;

  /// Whether the engines without a model (Apple's and Android's
  /// recognizers) take part: they ask for the Speech Recognition
  /// permission, and an unattended run where nobody can answer the dialog
  /// (an iOS simulator) leaves them out.
  final bool platformRecognizers;
}

/// What the check found: the figures of each step under its name (the
/// transcripts as a list, one per engine) and the bounds missed.
final class ChainCheckResult implements DemoCheckResult {
  @override
  final Map<String, Object?> report = {};

  @override
  final List<String> failures = [];

  /// Whether every result kept to its bound.
  bool get passed => failures.isEmpty;
}

/// Runs the check on [platform]'s processors, started for it and stopped
/// at its end, telling [log] each line as it goes.
Future<ChainCheckResult> runChainCheck(
  ChainPlatform platform, {
  ChainCheckSettings settings = const ChainCheckSettings(),
  void Function(String line)? log,
}) async {
  final ChainCheckResult result = ChainCheckResult();
  final void Function(String line) file = await platform.openCheckLog();
  void say(String line) {
    debugPrint(line);
    file(line);
    log?.call(line);
  }

  void report(String step, Object? value) {
    if (step == 'transcript') {
      (result.report['transcript'] ??= <Object?>[]) as List<Object?>
        ..add(value);
    } else {
      result.report[step] = value;
    }
    say('EXAMPLE_CHECK $step ${jsonEncode(value)}');
  }

  void fail(String why) {
    result.failures.add(why);
    say('EXAMPLE_CHECK_FAIL $why');
  }

  final MediaChain chain = MediaChain(await platform.start());
  report('engine', chain.processors.facts);
  try {
    final Map<String, Object?> truth =
        jsonDecode(await DemoFixtures.loadString('chain/speech_two.json'))
            as Map<String, Object?>;
    final String text = await DemoFixtures.loadString('chain/speech_two.txt');

    // Extraction: facts, sound, frame strip.
    final Extraction extraction = await chain.extract(await loadChainSample());
    final MediaInfo info = extraction.info;
    report('extract', {
      'info': info.toJson(),
      'soundSeconds': extraction.length.inMilliseconds / 1000,
      'frames': [
        for (final MediaFrame f in extraction.frames)
          {
            'ms': f.time.inMilliseconds,
            'size': '${f.width}x${f.height}',
            'bytes': f.bytes.length,
            'format': f.format.name,
          },
      ],
    });
    if (!info.hasVideo || info.width != 320 || info.height != 240) {
      fail('extract: the video is not 320x240 (${info.width}x${info.height})');
    }
    if ((extraction.length.inMilliseconds - 61160).abs() > 100) {
      fail('extract: sound of ${extraction.length}, not 61.16 s');
    }
    if (extraction.frames.length != 8 ||
        extraction.frames.any((MediaFrame f) => f.bytes.isEmpty)) {
      fail('extract: ${extraction.frames.length} frames, not 8 with pictures');
    }

    // Transcripts by every engine, side by side: those with a model first,
    // the platforms' own recognizers at the end, since they may wait for
    // the user's answer to a permission dialog.
    final List<EngineResult> results = [];
    Future<void> transcribeWith(Iterable<ChainEngine> engines) async {
      for (final ChainEngine engine in engines) {
        final ChainModel? model = engine.model;
        if (model != null && !settings.models.contains(model.id)) continue;
        final EngineResult answer = await chain.transcribe(
          engine,
          extraction,
          fetch: true,
        );
        results.add(answer);
        final MediaTranscript? transcript = answer.transcript;
        final double? wer = transcript == null
            ? null
            : wordErrorRate(text, transcript.toText());
        final int? bound = chainWerBounds[engine.id];
        report('transcript', {
          'engine': engine.id,
          'available': transcript != null,
          'reason': ?answer.reason,
          if (transcript != null) ...{
            'seconds': answer.elapsed.inMilliseconds / 1000,
            'segments': transcript.segments.length,
            'language': transcript.language,
            'wer': _round(wer! * 100, 1),
            'bound': bound,
            'sendsAudio': answer.description?.sendsAudio,
          },
        });
        if (model != null && transcript == null) {
          fail('${engine.id}: no transcript (${answer.reason})');
        }
        if (wer != null && bound != null && wer * 100 > bound) {
          fail('${engine.id}: WER ${_round(wer * 100, 1)} % above $bound %');
        }
        if (answer.description?.sendsAudio ?? false) {
          fail('${engine.id}: sends the sound off the device');
        }
      }
    }

    await transcribeWith(
      chain.engines.where((ChainEngine e) => e.model != null),
    );

    // Analysis.
    final ChainAnalysis analysis = await chain.analyse(extraction, speakers: 2);
    final Loudness loudness = analysis.signal.loudness;
    final double integrated = loudness.integrated ?? double.nan;
    final double range = loudness.range ?? double.nan;
    final double truePeak = analysis.signal.truePeakDbtp ?? double.nan;
    final SpanAgreement speech = spanAgreement(
      analysis.speech,
      _speechMarks(truth),
      extraction.length,
    );
    final DiarizationError speakers = diarizationError(
      analysis.turns,
      _sentenceMarks(truth),
      _speechMarks(truth),
      extraction.length,
    );
    report('analysis', {
      'integrated': _round(integrated, 2),
      'range': _round(range, 2),
      'truePeak': _round(truePeak, 2),
      'waveformBuckets': analysis.signal.waveform?.min.length,
      'spectrogramColumns': analysis.signal.spectrogram?.columns.length,
      'speechF1': _round(speech.f1, 3),
      'speakers': speakers.speakersFound,
      'der': _round(speakers.rate, 3),
      'events': [
        for (final SoundEvent e in analysis.events.take(3))
          {'name': e.name, 'p': _round(e.probability, 2)},
      ],
      'eventsReason': ?analysis.eventsReason,
      'music': musicFigures(analysis.music),
    });
    // The sample is speech: no key in it.
    musicMisses(analysis.music, const {}, expectNoKey: true).forEach(fail);
    if (!((integrated - chainReferenceIntegrated).abs() <=
        chainIntegratedBound)) {
      fail(
        'analysis: integrated ${_round(integrated, 2)} LUFS, '
        'not $chainReferenceIntegrated ± $chainIntegratedBound',
      );
    }
    if (!((range - chainReferenceRange).abs() <= chainRangeBound)) {
      fail(
        'analysis: range ${_round(range, 2)} LU, '
        'not $chainReferenceRange ± $chainRangeBound',
      );
    }
    if (analysis.signal.waveform == null ||
        analysis.signal.spectrogram == null) {
      fail('analysis: no waveform or spectrogram');
    }
    if (speech.f1 < chainSpeechF1Bound) {
      fail(
        'analysis: speech F1 ${_round(speech.f1, 3)} below '
        '$chainSpeechF1Bound',
      );
    }
    if (speakers.speakersFound != 2 || speakers.rate > chainDerBound) {
      fail(
        'analysis: ${speakers.speakersFound} speakers, DER '
        '${_round(speakers.rate, 3)} (two and at most $chainDerBound wanted)',
      );
    }
    if (chain.processors.soundEvents.available) {
      if (analysis.events.isEmpty || analysis.events.first.name != 'Speech') {
        fail('analysis: the likeliest sound is not Speech');
      }
    } else if (analysis.eventsReason == null) {
      fail('analysis: no sound events and no reason');
    }

    // The first transcript joined with the speakers, and exported.
    final MediaTranscript? first = results
        .map((EngineResult r) => r.transcript)
        .nonNulls
        .firstOrNull;
    if (first == null) {
      fail('join: no transcript to join');
    } else {
      final MediaTranscript joined = first.withSpeakers(analysis.turns);
      final int named = joined.segments
          .where((TranscriptSegment s) => s.speaker != null)
          .length;
      final String srt = joined.toSrt();
      final String vtt = joined.toWebVtt();
      final String srtAt = await platform.saveExport('speech_two.srt', srt);
      final String vttAt = await platform.saveExport('speech_two.vtt', vtt);
      report('export', {
        'engine': joined.engine,
        'segments': joined.segments.length,
        'withSpeaker': named,
        'srtBytes': srt.length,
        'vttBytes': vtt.length,
        'srt': srtAt,
        'vtt': vttAt,
      });
      if (named * 2 < joined.segments.length) {
        fail(
          'join: only $named of ${joined.segments.length} segments '
          'have a speaker',
        );
      }
      if (!srt.startsWith('1\n') || !srt.contains(' --> ')) {
        fail('export: the SRT does not start with cue 1');
      }
      if (!vtt.startsWith('WEBVTT\n') || !vtt.contains(' --> ')) {
        fail('export: the WebVTT has no header or cues');
      }
    }

    // The licences and attribution of what was fetched.
    final List<ChainLicence> licences = await chain.licences();
    report('licences', [for (final ChainLicence l in licences) l.id]);
    if (settings.models.contains('parakeet-tdt-0.6b-v3-int8') &&
        !licences.any(
          (ChainLicence l) =>
              l.id == 'parakeet-tdt-0.6b-v3-int8' && l.attribution != null,
        )) {
      fail('licences: Parakeet fetched without its attribution');
    }

    if (settings.platformRecognizers) {
      await transcribeWith(
        chain.engines.where((ChainEngine e) => e.model == null),
      );
    }
    report('sideBySide', [
      for (final EngineResult r in results)
        {
          'engine': r.engine.id,
          if (r.transcript != null)
            'seconds': r.elapsed.inMilliseconds / 1000
          else
            'unavailable': r.reason,
        },
    ]);

    if (settings.record) {
      await _checkRecording(platform, chain, report, fail);
    }
  } finally {
    await chain.dispose();
  }
  say('EXAMPLE_CHECK_FAILURES ${jsonEncode(result.failures)}');
  return result;
}

/// Records three seconds from the default microphone and puts the file
/// through extraction and analysis: the sound read back is as long as the
/// recording says it is.
Future<void> _checkRecording(
  ChainPlatform platform,
  MediaChain chain,
  void Function(String, Object?) report,
  void Function(String) fail,
) async {
  final MediaAudioRecorder recorder = await platform.createAudioRecorder();
  try {
    final MediaPermissionState permission = await recorder.permission(
      request: true,
    );
    final AudioRecorderCapabilities can = await recorder.capabilities();
    if (!can.available) {
      fail(
        'record: unavailable (${can.reason}; permission ${permission.name})',
      );
      return;
    }
    final AudioRecordingSession session = await recorder.start(
      AudioRecordingSettings(format: can.formats.first),
    );
    await Future<void>.delayed(const Duration(seconds: 3));
    final MediaRecording recording = await session.stop();
    final Extraction extraction = await chain.extract(recording.source);
    final AudioAnalysis signal = await chain.levels(extraction);
    report('record', {
      'recording': recording.toJson(),
      'soundSeconds': extraction.length.inMilliseconds / 1000,
      'peakDbfs': _round(signal.peakDbfs, 1),
    });
    // The chain's part: the recording read back whole. How exactly a
    // recording keeps to the time asked is the recorder's own check.
    final int ms = extraction.length.inMilliseconds;
    final int recorded = recording.duration.inMilliseconds;
    if (recorded < 1000 || (ms - recorded).abs() > 150) {
      fail('record: ${recorded / 1000} s recorded, ${ms / 1000} s read back');
    }
  } on MediaException catch (e) {
    fail('record: ${e.message} ${e.detail ?? ''}');
  } finally {
    await recorder.dispose();
  }
}

List<TimeSpan> _speechMarks(Map<String, Object?> truth) => [
  for (final List<Object?> s
      in ((truth['speech'] as List<Object?>?) ?? const [])
          .cast<List<Object?>>())
    TimeSpan(_duration(s[0]! as num), _duration(s[1]! as num)),
];

/// The marked sentences as turns of two speakers: the sample's six FLEURS
/// readers by their `speaker` label, men and women. The chain tells the
/// separation there are two speakers, and the men/women split is the only
/// two-speaker reference the passage has; the analysis check, which does not
/// tell the number, is held to the readers instead
/// (`AnalysisFixtures.speakerTurns`).
List<SpeakerTurn> _sentenceMarks(Map<String, Object?> truth) => [
  for (final Map<Object?, Object?> s
      in ((truth['sentences'] as List<Object?>?) ?? const [])
          .cast<Map<Object?, Object?>>())
    SpeakerTurn(
      span: TimeSpan(
        _duration(s['start']! as num),
        _duration(s['end']! as num),
      ),
      speaker: s['speaker']! as String,
    ),
];

Duration _duration(num seconds) =>
    Duration(microseconds: (seconds * 1e6).round());

/// [value] to [digits] places; NaN (no value) as null, so it stays JSON.
double? _round(double value, int digits) =>
    value.isFinite ? double.parse(value.toStringAsFixed(digits)) : null;
