/// The extraction check as a page a user starts and copies the report of.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_media_extract/tom_media_extract.dart';

import '../check_lines.dart';
import '../check_page.dart';
import '../device.dart';
import '../report.dart';
import 'check.dart';

/// Runs [runExtractionCheck] with [extractor] on a [DemoCheckPage]: its
/// progress file by file, then the report with [device] at its top, told
/// to [onReport] (the demo application saves it).
class ExtractionCheckPage extends StatelessWidget {
  const ExtractionCheckPage({
    super.key,
    required this.extractor,
    this.device,
    this.onReport,
  });

  /// The extractor under check.
  final MediaExtractor extractor;
  final DemoDevice? device;
  final void Function(DemoReport report)? onReport;

  @override
  Widget build(BuildContext context) => DemoCheckPage(
    title: 'Extraction check',
    description:
        'Reads the sound and frames of four generated videos (MP4, MOV, '
        'WebM, MKV) and two recordings. It holds the sound to the 440 Hz '
        'tone, ranges to the sample and their neighbours, frames to the '
        'numbers their pictures carry. A refusal this platform is known '
        'for (Apple and WebM or MKV, a missing GStreamer plug-in, AMR '
        'sound) is reported, not failed.',
    run: (void Function(String line) log) =>
        runExtractionCheck(extractor, log: log),
    device: device,
    onReport: onReport,
    tag: 'EXTRACT_CHECK',
    lineStyle: DemoCheckLineStyle.entryObject,
  );
}
