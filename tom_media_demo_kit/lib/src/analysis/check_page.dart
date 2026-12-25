/// The analysis check as a page: what it holds, a button, its report.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_media_extract/tom_media_extract.dart' show MediaExtractor;

import '../check_lines.dart';
import '../check_page.dart';
import '../device.dart';
import '../report.dart';
import 'check.dart';
import 'models.dart';
import 'music.dart';

/// Runs [runAnalysisCheck] on a [DemoCheckPage], with the arguments it
/// passes on; for a host that shows the check rather than printing it.
class AnalysisCheckPage extends StatelessWidget {
  const AnalysisCheckPage({
    super.key,
    required this.extractor,
    required this.openModels,
    required this.musicAnalyzer,
    this.transcript = false,
    this.soundEventsUnavailableBecause,
    this.device,
    this.onReport,
  });

  /// Decodes the fixtures.
  final MediaExtractor extractor;

  /// Opens the analyzers with models (and the transcriber with
  /// [transcript]).
  final AnalysisModelsOpener openModels;

  /// Makes the tempo and key analyzer.
  final MusicAnalyzerFactory musicAnalyzer;

  /// Also joins a transcript with the speakers.
  final bool transcript;

  /// See [runAnalysisCheck].
  final String? soundEventsUnavailableBecause;

  final DemoDevice? device;
  final void Function(DemoReport report)? onReport;

  @override
  Widget build(BuildContext context) => DemoCheckPage(
    title: 'Analysis check',
    description:
        'Every analysis fixture through loudness, tempo and key, speech '
        'stretches, who speaks when and sound events'
        '${transcript ? ', with a transcript joined to the speakers' : ''}, '
        'each held to the bound the design measured: loudness within '
        '0.4 LU of FFmpeg, speech F1 and diarization error within 3 points '
        'of the measurement, the music at the tempo (within 4 %) and in the '
        'key it was made with, no key in speech, the obvious sound named '
        'first.',
    device: device,
    onReport: onReport,
    tag: 'ANALYSIS_CHECK',
    lineStyle: DemoCheckLineStyle.keyedEntries,
    run: (void Function(String line) log) => runAnalysisCheck(
      extractor,
      openModels: openModels,
      musicAnalyzer: musicAnalyzer,
      transcript: transcript,
      soundEventsUnavailableBecause: soundEventsUnavailableBecause,
      log: log,
    ),
  );
}
