import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:tom_media_capture_record/tom_media_capture_record.dart';
import 'package:tom_media_demo_kit/analysis.dart';
import 'package:tom_media_demo_kit/camera.dart';
import 'package:tom_media_demo_kit/chain.dart';
import 'package:tom_media_demo_kit/extract.dart';
import 'package:tom_media_demo_kit/record.dart';
import 'package:tom_media_demo_kit/transcribe.dart';

import 'checks/catalogue.dart';
import 'guided/guided_pages.dart';
import 'pages/checks_page.dart';
import 'pages/device_page.dart';
import 'pages/report_page.dart';
import 'pages/storage_page.dart';
import 'services.dart';
import 'session.dart';
import 'shell.dart';

/// The demo's entries, in the order of the navigation: the device page,
/// one entry per module, the whole chain, the storage, the checks, the
/// guided runs and the report. [options] is what the person chose for the checks, shared
/// by the Checks page and the guided steps.
List<DemoSection> demoSections(DemoServices services, CheckOptions options) {
  late final List<DemoSection> sections;

  // A guided step opens an entry on a page of its own, over the run.
  void openEntry(BuildContext context, String title, DemoSession session) {
    final DemoSection s = sections.firstWhere(
      (DemoSection s) => s.title == title,
    );
    unawaited(
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (BuildContext context) => Scaffold(
            appBar: AppBar(title: Text(s.title)),
            body: s.build(context, session),
          ),
        ),
      ),
    );
  }

  sections = [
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
      description: 'Loudness, speech, speakers and sound events.',
      build: (BuildContext context, DemoSession session) => AnalysisView(
        extractor: services.extractor,
        openModels: services.analysisModels,
        musicAnalyzer: services.musicAnalyzer,
      ),
    ),
    DemoSection(
      title: 'Whole chain',
      icon: Icons.account_tree,
      description: 'Record, extract, transcribe, analyse and export in one go.',
      build: (BuildContext context, DemoSession session) => ListenableBuilder(
        listenable: services.storage,
        builder: (BuildContext context, _) => ChainScreen(
          platform: services.chain,
          storage: services.storage.storage,
        ),
      ),
    ),
    DemoSection(
      title: 'Storage',
      icon: Icons.cloud_outlined,
      description:
          'Where media is opened from and results are saved: GitHub, or a '
          'folder on a desktop.',
      build: (BuildContext context, DemoSession session) =>
          StoragePage(hub: services.storage),
    ),
    DemoSection(
      title: 'Checks',
      icon: Icons.fact_check,
      description: 'Every module held to its bounds, with the lines it prints.',
      build: (BuildContext context, DemoSession session) =>
          ChecksPage(session: session, services: services, options: options),
    ),
    DemoSection(
      title: 'Guided runs',
      icon: Icons.checklist,
      description: 'The by-hand runs, step by step, with your notes.',
      build: (BuildContext context, DemoSession session) => GuidedRunsPage(
        session: session,
        services: services,
        options: options,
        openEntry: openEntry,
      ),
    ),
    DemoSection(
      title: 'Report',
      icon: Icons.summarize,
      description: 'This device: saved, shared, copied.',
      build: (BuildContext context, DemoSession session) =>
          ReportPage(session: session),
    ),
  ];
  return sections;
}

Widget _waiting(Object? error) => Center(
  child: error == null
      ? const CircularProgressIndicator()
      : Text('Could not start: $error'),
);
