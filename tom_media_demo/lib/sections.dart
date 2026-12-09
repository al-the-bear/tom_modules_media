import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:tom_media_capture_record/tom_media_capture_record.dart';
import 'package:tom_media_demo_kit/analysis.dart';
import 'package:tom_media_demo_kit/camera.dart';
import 'package:tom_media_demo_kit/chain.dart';
import 'package:tom_media_demo_kit/extract.dart';
import 'package:tom_media_demo_kit/record.dart';
import 'package:tom_media_demo_kit/tom_media_demo_kit.dart';
import 'package:tom_media_demo_kit/transcribe.dart';

import 'pages/checks_page.dart';
import 'pages/device_page.dart';
import 'platform/sherpa_transcribers.dart';
import 'services.dart';
import 'shell.dart';

/// The demo's entries, in the order of the navigation: the device page,
/// one entry per module, the whole chain and the checks.
List<DemoSection> demoSections(DemoServices services) => [
  DemoSection(
    title: 'Device',
    icon: Icons.devices_other,
    description: 'The machine every report of this run names.',
    build: (BuildContext context, DemoSession session) =>
        DevicePage(device: session.device),
  ),
  DemoSection(
    title: 'Record',
    icon: Icons.mic,
    description: 'Sound in every format the platform offers, with the level.',
    build: (BuildContext context, DemoSession session) =>
        FutureBuilder<RecordAudioRecorder>(
          future: services.audioRecorder(),
          builder:
              (BuildContext context, AsyncSnapshot<RecordAudioRecorder> s) =>
                  s.hasData
                  ? AudioRecorderPanel(recorder: s.data!)
                  : _waiting(s.error),
        ),
  ),
  DemoSection(
    title: 'Camera',
    icon: Icons.videocam,
    description: 'Video with sound from each camera, with its live picture.',
    build: (BuildContext context, DemoSession session) => CameraRecorderPanel(
      recorder: services.videoRecorder,
      open: services.openCamera,
    ),
  ),
  DemoSection(
    title: 'Extract',
    icon: Icons.movie_filter,
    description: "A file's facts, its sound and its pictures.",
    build: (BuildContext context, DemoSession session) =>
        ExtractFixtureView(extractor: services.extractor),
  ),
  DemoSection(
    title: 'Transcribe',
    icon: Icons.subtitles,
    description: 'Speech to text with every engine of this platform.',
    build: (BuildContext context, DemoSession session) =>
        FixtureTranscriptionPanel(transcribers: services.transcribers()),
  ),
  DemoSection(
    title: 'Analyse',
    icon: Icons.graphic_eq,
    description: 'Loudness, speech, speakers, sound events, tempo and key.',
    build: (BuildContext context, DemoSession session) => AnalysisView(
      extractor: services.extractor,
      openModels: services.analysisModels,
    ),
  ),
  DemoSection(
    title: 'Whole chain',
    icon: Icons.account_tree,
    description: 'Record, extract, transcribe, analyse and export in one go.',
    build: (BuildContext context, DemoSession session) =>
        ChainScreen(platform: services.chain),
  ),
  DemoSection(
    title: 'Checks',
    icon: Icons.fact_check,
    description: 'Every module held to its bounds; the reports of this run.',
    build: (BuildContext context, DemoSession session) =>
        ChecksPage(session: session, checks: demoChecks(services)),
  ),
];

/// Every check of the modules, as the Checks page lists them.
List<DemoCheckEntry> demoChecks(DemoServices services) => [
  DemoCheckEntry(
    title: 'Recording',
    description: 'Every format records and reads back as recorded.',
    build: (BuildContext context, DemoSession session) => DemoCheckPage(
      title: 'Recording',
      description:
          'Records two seconds in every format the platform offers and '
          'reads each file back: its format, length and sound.',
      device: session.device,
      onReport: session.addReport,
      run: (void Function(String) log) async =>
          runAudioRecorderCheck(await services.audioRecorder(), log: log),
    ),
  ),
  DemoCheckEntry(
    title: 'Camera',
    description: 'A short video records with its sound, from the camera.',
    build: (BuildContext context, DemoSession session) => CameraRecorderPanel(
      recorder: services.videoRecorder,
      open: services.openCamera,
      check: true,
      onCheck: (CameraCheck check) => session.addReport(
        DemoReport(title: 'Camera', result: check, device: session.device),
      ),
    ),
  ),
  DemoCheckEntry(
    title: 'Extraction',
    description: 'Facts, sound and frames of every fixture video.',
    build: (BuildContext context, DemoSession session) => ExtractionCheckPage(
      extractor: services.extractor,
      device: session.device,
      onReport: session.addReport,
    ),
  ),
  DemoCheckEntry(
    title: 'Transcription (sherpa-onnx)',
    description:
        "Each model's word error rate on the FLEURS fixtures, held to the "
        'measured bounds, with the work per second of sound.',
    build: (BuildContext context, DemoSession session) => DemoCheckPage(
      title: 'Transcription (sherpa-onnx)',
      description:
          'Fetches whisper-base, whisper-small and parakeet-v3 (with Silero '
          'VAD) and transcribes every fixture with each; downloads several '
          'hundred megabytes the first time.',
      device: session.device,
      onReport: session.addReport,
      run: (void Function(String) log) => runSherpaTranscriptCheck(
        models: modelsByName.keys.toList(),
        mirror: services.config.mirror,
        threads: services.config.threads,
        log: log,
      ),
    ),
  ),
  if (services.hasPlatformRecognizer)
    DemoCheckEntry(
      title: services.isAndroid ? "Android's recognizer" : "Apple's recognizer",
      description: services.isAndroid
          ? 'Which languages the recognizer offers, and that it keeps its word.'
          : 'The word error rate on the FLEURS fixtures, per language.',
      build: (BuildContext context, DemoSession session) => services.isAndroid
          ? LanguageAvailabilityList(
              open: services.openAndroid,
              languages: const ['en-US', 'de-DE'],
              onDone: (DemoCheckResult r) => session.addReport(
                DemoReport(
                  title: "Android's recognizer",
                  result: r,
                  device: session.device,
                ),
              ),
            )
          : DemoCheckPage(
              title: "Apple's recognizer",
              description:
                  'Transcribes every fixture with the system recognizer on '
                  'the device and holds each word error rate to its bound.',
              device: session.device,
              onReport: session.addReport,
              run: (void Function(String) log) => runTranscriptionCheck(
                transcribers: [services.apple],
                log: log,
              ),
            ),
    ),
  DemoCheckEntry(
    title: 'Analysis',
    description: 'Loudness, speech, speakers and sound events on the fixtures.',
    build: (BuildContext context, DemoSession session) => AnalysisCheckPage(
      extractor: services.extractor,
      openModels: services.analysisModels,
      soundEventsUnavailableBecause: kIsWeb ? 'WebAssembly' : null,
      device: session.device,
      onReport: session.addReport,
    ),
  ),
  DemoCheckEntry(
    title: 'Whole chain',
    description: 'The sample video through every step, each held to a bound.',
    build: (BuildContext context, DemoSession session) => DemoCheckPage(
      title: 'Whole chain',
      description:
          'Extracts the sample video, transcribes it with every engine, '
          'analyses it and holds every result to its bound.',
      device: session.device,
      onReport: session.addReport,
      run: (void Function(String) log) =>
          runChainCheck(services.chain, log: log),
    ),
  ),
];

Widget _waiting(Object? error) => Center(
  child: error == null
      ? const CircularProgressIndicator()
      : Text('Could not start: $error'),
);
