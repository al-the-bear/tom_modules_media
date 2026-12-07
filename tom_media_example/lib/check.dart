/// The check of the whole chain: the bundled video `speech_two.mp4` (two
/// voices reading a FLEURS passage over a test picture) extracted,
/// transcribed by every engine the platform has, analysed, joined and
/// exported, each result held to a bound; optionally a fresh audio
/// recording put through extraction and analysis.
///
/// Every result is printed as `EXAMPLE_CHECK <step> <json>`, the failures
/// last as `EXAMPLE_CHECK_FAILURES <json list>`; on a native platform the
/// same lines go to `example_check.log` in the application's support
/// directory, for a run started with `open` (macOS asks for the Speech
/// Recognition permission only of an application started as one).
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:tom_media_analysis_sherpa/tom_media_analysis_sherpa.dart';
import 'package:tom_media_capture_record/tom_media_capture_record.dart';

import 'chain.dart';
import 'platform.dart';

/// The word error rate (%) each engine is held to on the fixture: the bound
/// of its measurements on the same passage (§ 13.2 of the audio/video
/// research), the highest measured value plus 3 points.
const Map<String, int> werBounds = {
  'sherpa:whisper-base-int8': 17,
  'sherpa:whisper-small-int8': 12,
  'sherpa:parakeet-tdt-0.6b-v3-int8': 22,
  'apple': 21,
  'android': 21,
};

/// The fixture's loudness by FFmpeg's `ebur128` filter (§ 14.2), and how
/// far the analysis may be from it.
const double referenceIntegrated = -24.9;
const double referenceRange = 9.0;
const double integratedBound = 0.5;
const double rangeBound = 1.0;

/// F1 of the speech stretches and DER of the speakers told there are two
/// (the bounds of the analysis check for the same passage).
const double speechF1Bound = 0.91;
const double derBound = 0.23;

/// The check's settings, from `--dart-define`s.
final class CheckSettings {
  const CheckSettings({
    this.models = const ['whisper-base-int8', 'parakeet-tdt-0.6b-v3-int8'],
    this.mirror,
    this.threads = 2,
    this.record = false,
    this.platformRecognizers = true,
  });

  /// From `MODELS` (comma-separated sherpa-onnx model ids), `MIRROR`,
  /// `THREADS`, `RECORD` and `PLATFORM_RECOGNIZERS`.
  factory CheckSettings.fromEnvironment() {
    const String models = String.fromEnvironment(
      'MODELS',
      defaultValue: 'whisper-base-int8,parakeet-tdt-0.6b-v3-int8',
    );
    const String mirror = String.fromEnvironment('MIRROR');
    return CheckSettings(
      models: models.split(',').where((String m) => m.isNotEmpty).toList(),
      mirror: mirror.isEmpty ? null : Uri.parse(mirror),
      threads: const int.fromEnvironment('THREADS', defaultValue: 2),
      record: const bool.fromEnvironment('RECORD'),
      platformRecognizers: const bool.fromEnvironment(
        'PLATFORM_RECOGNIZERS',
        defaultValue: true,
      ),
    );
  }

  final List<String> models;
  final Uri? mirror;
  final int threads;
  final bool record;

  /// Whether Apple's and Android's recognizers take part: they ask for the
  /// Speech Recognition permission, and an unattended run where nobody can
  /// answer the dialog (an iOS simulator) leaves them out.
  final bool platformRecognizers;
}

/// Runs the check and answers the failures, empty when it passed.
Future<List<String>> runChainCheck(CheckSettings settings) async {
  final List<String> failures = [];
  final void Function(String line) log = await openCheckLog();
  void say(String line) {
    debugPrint(line);
    log(line);
  }

  void report(String step, Object? value) =>
      say('EXAMPLE_CHECK $step ${jsonEncode(value)}');
  void fail(String why) {
    failures.add(why);
    say('EXAMPLE_CHECK_FAIL $why');
  }

  final MediaChain chain = await MediaChain.open(
    mirror: settings.mirror,
    threads: settings.threads,
  );
  report('engine', {
    'runsIn': chain.engine.runsIn,
    'threads': chain.engine.threads,
  });
  try {
    final ByteData data = await rootBundle.load(
      'assets/fixtures/speech_two.mp4',
    );
    final Map<String, Object?> truth =
        jsonDecode(
              await rootBundle.loadString('assets/fixtures/speech_two.json'),
            )
            as Map<String, Object?>;
    final String text = await rootBundle.loadString(
      'assets/fixtures/speech_two.txt',
    );

    // Extraction: facts, sound, frame strip.
    final Extraction extraction = await chain.extract(
      MediaSource.bytes(data.buffer.asUint8List(), name: 'speech_two.mp4'),
    );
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

    // Transcripts by every engine, side by side: sherpa-onnx's first, the
    // platforms' own recognizers at the end, since they may wait for the
    // user's answer to a permission dialog.
    final List<EngineResult> results = [];
    Future<void> transcribeWith(Iterable<EngineOption> options) async {
      for (final EngineOption option in options) {
        final MediaModel? model = option.model;
        if (model != null && !settings.models.contains(model.id)) continue;
        final EngineResult result = await chain.transcribe(
          option,
          extraction,
          fetch: true,
        );
        results.add(result);
        final MediaTranscript? transcript = result.transcript;
        final double? wer = transcript == null
            ? null
            : wordErrorRate(text, transcript.toText());
        report('transcript', {
          'engine': option.id,
          'available': transcript != null,
          'reason': ?result.reason,
          if (transcript != null) ...{
            'seconds': result.elapsed.inMilliseconds / 1000,
            'segments': transcript.segments.length,
            'language': transcript.language,
            'wer': _round(wer! * 100, 1),
            'bound': werBounds[option.id],
            'sendsAudio': result.description?.sendsAudio,
          },
        });
        if (model != null && transcript == null) {
          fail('${option.id}: no transcript (${result.reason})');
        }
        if (wer != null && wer * 100 > werBounds[option.id]!) {
          fail(
            '${option.id}: WER ${_round(wer * 100, 1)} % above '
            '${werBounds[option.id]} %',
          );
        }
        if (result.description?.sendsAudio ?? false) {
          fail('${option.id}: sends the sound off the device');
        }
      }
    }

    await transcribeWith(
      MediaChain.engines.where((EngineOption o) => o.model != null),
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
    });
    if (!((integrated - referenceIntegrated).abs() <= integratedBound)) {
      fail(
        'analysis: integrated ${_round(integrated, 2)} LUFS, '
        'not $referenceIntegrated ± $integratedBound',
      );
    }
    if (!((range - referenceRange).abs() <= rangeBound)) {
      fail(
        'analysis: range ${_round(range, 2)} LU, '
        'not $referenceRange ± $rangeBound',
      );
    }
    if (analysis.signal.waveform == null ||
        analysis.signal.spectrogram == null) {
      fail('analysis: no waveform or spectrogram');
    }
    if (speech.f1 < speechF1Bound) {
      fail('analysis: speech F1 ${_round(speech.f1, 3)} below $speechF1Bound');
    }
    if (speakers.speakersFound != 2 || speakers.rate > derBound) {
      fail(
        'analysis: ${speakers.speakersFound} speakers, DER '
        '${_round(speakers.rate, 3)} (two and at most $derBound wanted)',
      );
    }
    if (chain.engine.tagsSoundEvents) {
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
      final String srtAt = await saveExport('speech_two.srt', srt);
      final String vttAt = await saveExport('speech_two.vtt', vtt);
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
    final List<ModelLicence> licences = await chain.store.licences();
    report('licences', [for (final ModelLicence l in licences) l.id]);
    if (settings.models.contains('parakeet-tdt-0.6b-v3-int8') &&
        !licences.any(
          (ModelLicence l) =>
              l.id == 'parakeet-tdt-0.6b-v3-int8' && l.attribution != null,
        )) {
      fail('licences: Parakeet fetched without its attribution');
    }

    if (settings.platformRecognizers) {
      await transcribeWith(
        MediaChain.engines.where((EngineOption o) => o.model == null),
      );
    }
    report('sideBySide', [
      for (final EngineResult r in results)
        {
          'engine': r.option.id,
          if (r.transcript != null)
            'seconds': r.elapsed.inMilliseconds / 1000
          else
            'unavailable': r.reason,
        },
    ]);

    if (settings.record) await _checkRecording(chain, report, fail);
  } finally {
    await chain.dispose();
  }
  say('EXAMPLE_CHECK_FAILURES ${jsonEncode(failures)}');
  return failures;
}

/// Records three seconds from the default microphone and puts the file
/// through extraction and analysis: the sound read back is as long as the
/// recording says it is.
Future<void> _checkRecording(
  MediaChain chain,
  void Function(String, Object?) report,
  void Function(String) fail,
) async {
  final RecordAudioRecorder recorder = RecordAudioRecorder(
    host: await createRecordHost(),
  );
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
