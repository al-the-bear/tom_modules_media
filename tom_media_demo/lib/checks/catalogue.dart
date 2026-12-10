import 'package:flutter/foundation.dart';
import 'package:tom_media_demo_kit/analysis.dart';
import 'package:tom_media_demo_kit/camera.dart';
import 'package:tom_media_demo_kit/chain.dart';
import 'package:tom_media_demo_kit/extract.dart';
import 'package:tom_media_demo_kit/record.dart';
import 'package:tom_media_demo_kit/tom_media_demo_kit.dart';
import 'package:tom_media_demo_kit/transcribe.dart';
import 'package:tom_media_model/tom_media_model.dart' show MediaSource;

import '../platform/sherpa_transcribers.dart';
import '../services.dart';
import '../session.dart';
import 'test_hour.dart';

/// What a person chooses before a check runs.
final class CheckOptions {
  CheckOptions({
    List<String>? models,
    this.longFile,
    this.platformRecognizers = true,
  }) : models = models ?? List.of(modelsByName.keys);

  /// The sherpa-onnx models the transcript check runs (names of
  /// `modelsByName`: whisper-base, whisper-small, parakeet-v3).
  List<String> models;

  /// The file the long-file check reads; null: the test hour, written on
  /// the device first.
  MediaSource? longFile;

  /// Whether Apple's or Android's recognizer runs. Under `flutter test` on
  /// macOS the recognizer asks the process that started the application
  /// for its permission, the terminal, which has no usage description, and
  /// macOS ends the application; such a run leaves it out and says so.
  bool platformRecognizers;
}

/// One check of the modules: what a by-hand todo started from a terminal,
/// as a button. Its lines are the ones the terminal run prints.
final class DemoCheck {
  const DemoCheck({
    required this.id,
    required this.title,
    required this.description,
    required this.tag,
    required this.run,
    this.style = DemoCheckLineStyle.whole,
    this.failuresLine = true,
    this.isAvailable = _always,
  });

  final String id;
  final String title;
  final String description;

  /// The tag of its lines (`RECORD_CHECK`).
  final String tag;
  final DemoCheckLineStyle style;
  final bool failuresLine;

  /// Whether it runs on this platform (Apple's recognizer: macOS and iOS).
  final bool Function(DemoServices services) isAvailable;

  final Future<DemoCheckResult> Function(
    DemoServices services,
    CheckOptions options,
    void Function(String line) log,
  )
  run;

  /// The lines of [result] under this check's tag.
  List<String> linesOf(DemoCheckResult result) =>
      demoCheckLines(tag, result, style: style, failuresLine: failuresLine);
}

bool _always(DemoServices services) => true;

/// Android's recognizer has no measured bound yet: its word error rates are
/// recorded on every fixture, and a bound of 100 % fails nothing.
const Map<String, int> _recordOnly = {
  'en_clean': 100,
  'en_noisy': 100,
  'en_two': 100,
  'de_clean': 100,
  'de_noisy': 100,
  'de_two': 100,
};

/// Every check, in the order a run goes through them.
final List<DemoCheck> demoChecks = [
  DemoCheck(
    id: 'record',
    title: 'Recording',
    description:
        'Records two seconds in every format the platform offers and reads '
        'each file back: its format, length and sound.',
    tag: 'RECORD_CHECK',
    run: (services, options, log) async =>
        runAudioRecorderCheck(await services.audioRecorder(), log: log),
  ),
  DemoCheck(
    id: 'camera',
    title: 'Camera',
    description:
        'Records three seconds of video with sound from the default camera '
        'and reads it back: its length, picture size and sound.',
    tag: 'CAMERA_CHECK',
    run: (services, options, log) => runCameraCheck(
      services.videoRecorder,
      open: services.openCamera,
      log: log,
    ),
  ),
  DemoCheck(
    id: 'extract',
    title: 'Extraction',
    description:
        "Every fixture video's facts, sound and frames, held to the tone and "
        'the frame numbers their pictures carry.',
    tag: 'EXTRACT_CHECK',
    style: DemoCheckLineStyle.entryObject,
    run: (services, options, log) =>
        runExtractionCheck(services.extractor, log: log),
  ),
  DemoCheck(
    id: 'hour',
    title: 'A long file',
    description:
        'Reads the whole sound of a long file in chunks and measures the '
        'time and the memory it takes: the test hour written on the device '
        '(a 440 Hz tone), or a file picked.',
    tag: 'EXTRACT_HOUR',
    failuresLine: false,
    run: (services, options, log) async {
      MediaSource? source = options.longFile;
      if (source == null) {
        if (!canGenerateTestHour) {
          return DemoCheckValues(
            failures: ['no file picked, and this platform writes no hour'],
          );
        }
        log('writing the test hour');
        source = MediaSource.file(
          await generateTestHour(
            onProgress: (double f) => log('written ${(f * 100).round()} %'),
          ),
        );
      }
      final LongReadMeasure measure = await measureLongRead(
        services.extractor,
        source,
        log: log,
      );
      measure.report['file'] = '$source';
      return measure;
    },
  ),
  DemoCheck(
    id: 'transcript',
    title: 'Transcription (sherpa-onnx)',
    description:
        "Each chosen model's word error rate on the FLEURS fixtures, held to "
        'the measured bounds, with the work per second of sound. The models '
        "download from sherpa-onnx's GitHub release the first time.",
    tag: 'TRANSCRIPT_CHECK',
    style: DemoCheckLineStyle.keyedEntries,
    run: (services, options, log) => runSherpaTranscriptCheck(
      models: options.models,
      mirror: services.config.mirror,
      threads: services.config.threads,
      log: log,
    ),
  ),
  DemoCheck(
    id: 'apple',
    title: "Apple's recognizer",
    description:
        'The word error rate of the system recognizer on the FLEURS fixtures, '
        'per language, on the device. Siri and Dictation must be on, and '
        'Speech Recognition allowed when asked.',
    tag: 'APPLE_CHECK',
    failuresLine: false,
    isAvailable: (services) => services.hasAppleRecognizer,
    run: (services, options, log) async {
      if (!options.platformRecognizers) return _skippedRecognizer;
      final TranscriptionCheckResult check = await runTranscriptionCheck(
        transcribers: [services.apple],
        log: log,
      );
      return DemoCheckValues(
        report: {...?check.figuresOf('apple'), 'failures': check.failures},
        failures: check.failures,
      );
    },
  ),
  DemoCheck(
    id: 'android',
    title: "Android's recognizer",
    description:
        'Which languages the recognizer offers and that it keeps its word, '
        'then its word error rate on the FLEURS fixtures (recorded; no bound '
        'is measured yet). It answers only with the language pack installed.',
    tag: 'ANDROID_CHECK',
    failuresLine: false,
    isAvailable: (services) => services.isAndroid,
    run: (services, options, log) async {
      if (!options.platformRecognizers) return _skippedRecognizer;
      final DemoCheckResult availability = await runAvailabilityCheck(
        open: services.openAndroid,
        languages: const ['en-US', 'de-DE'],
      );
      final TranscriptionCheckResult wer = await runTranscriptionCheck(
        transcribers: [
          NamedTranscriber(
            name: 'android',
            opensPerLanguage: true,
            open: services.openAndroid,
            werBounds: _recordOnly,
          ),
        ],
        log: log,
      );
      return DemoCheckValues(
        report: {
          ...availability.report,
          'wer': wer.figuresOf('android'),
          'failures': [...availability.failures],
        },
        failures: availability.failures,
      );
    },
  ),
  DemoCheck(
    id: 'analysis',
    title: 'Analysis',
    description:
        'Every analysis fixture through loudness, tempo and key, speech '
        'stretches, who speaks when and sound events, each held to the bound '
        'the design measured.',
    tag: 'ANALYSIS_CHECK',
    style: DemoCheckLineStyle.keyedEntries,
    run: (services, options, log) => runAnalysisCheck(
      services.extractor,
      openModels: services.analysisModels,
      musicAnalyzer: services.musicAnalyzer,
      soundEventsUnavailableBecause: kIsWeb ? 'WebAssembly' : null,
      log: log,
    ),
  ),
  DemoCheck(
    id: 'chain',
    title: 'Whole chain',
    description:
        'The sample video extracted, transcribed by every engine, analysed '
        'and exported, each result held to its bound.',
    tag: 'EXAMPLE_CHECK',
    style: DemoCheckLineStyle.keyedEntries,
    run: (services, options, log) => runChainCheck(
      services.chain,
      settings: ChainCheckSettings(
        platformRecognizers: options.platformRecognizers,
      ),
      log: log,
    ),
  ),
];

final DemoCheckValues _skippedRecognizer = DemoCheckValues(
  report: {
    'skipped':
        'started under flutter test, where macOS ends the application at '
        "the recognizer's permission request; run it from the app",
  },
);

/// The check [id].
DemoCheck checkNamed(String id) =>
    demoChecks.firstWhere((DemoCheck c) => c.id == id);

/// Runs [check] and makes its report: the lines, the time it took; a check
/// that throws is a failure with what it threw.
Future<DemoReport> runCheck(
  DemoCheck check,
  DemoServices services,
  DemoSession session,
  CheckOptions options, {
  void Function(String line)? log,
}) async {
  final Stopwatch clock = Stopwatch()..start();
  DemoCheckResult result;
  try {
    result = await check.run(services, options, log ?? (_) {});
  } on Object catch (e) {
    result = DemoCheckValues(failures: ['the check threw: $e']);
  }
  final DemoReport report = DemoReport(
    title: check.title,
    result: result,
    device: session.device,
    tag: check.tag,
    lines: check.linesOf(result),
    elapsed: clock.elapsed,
  );
  session.addReport(report);
  return report;
}

/// Runs every check this platform has, one after the other, each added to
/// [session]; [onCheck] is told each as it starts.
Future<List<DemoReport>> runAllChecks(
  DemoServices services,
  DemoSession session,
  CheckOptions options, {
  void Function(DemoCheck check)? onCheck,
  void Function(String line)? log,
}) async {
  final List<DemoReport> reports = [];
  for (final DemoCheck c in demoChecks) {
    if (!c.isAvailable(services)) continue;
    onCheck?.call(c);
    reports.add(await runCheck(c, services, session, options, log: log));
  }
  return reports;
}
