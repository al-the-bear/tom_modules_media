/// Sound and frames out of media files with `tom_media_extract_platform`.
///
/// `flutter run` shows the fixtures: a file's facts, its tone and a strip of
/// thumbnails. With `--dart-define=CHECK=true` it runs the check over every
/// fixture instead and prints `EXTRACT_CHECK {json}` per file and
/// `EXTRACT_CHECK_FAILURES [...]`. With `--dart-define=HOUR=<file>` it reads
/// the sound of a long file whole (in a browser a URL relative to the page)
/// and prints `EXTRACT_HOUR {json}`: the time it took and, in Chrome, the
/// most memory it held.
///
/// The screen, the check and the measurement are `tom_media_demo_kit`'s;
/// this example constructs the platform extractor and passes it in.
library;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:tom_media_demo_kit/extract.dart';
import 'package:tom_media_extract_platform/tom_media_extract_platform.dart';
import 'package:tom_media_demo_kit/tom_media_demo_kit.dart'
    show demoCheckLines, DemoCheckLineStyle;

const bool _check = bool.fromEnvironment('CHECK');
const String _hour = String.fromEnvironment('HOUR');

void main() => runApp(ExtractExampleApp(extractor: PlatformMediaExtractor()));

class ExtractExampleApp extends StatelessWidget {
  const ExtractExampleApp({super.key, required this.extractor});

  final MediaExtractor extractor;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Extraction',
    theme: ThemeData(colorSchemeSeed: Colors.blueGrey),
    home: Scaffold(
      appBar: AppBar(title: const Text('Extraction')),
      body: _hour.isNotEmpty
          ? _Outcome(() => _runHour(extractor))
          : _check
          ? _Outcome(() => _runCheck(extractor))
          : ExtractFixtureView(extractor: extractor),
    ),
  );
}

Future<String> _runHour(MediaExtractor extractor) async {
  final MediaSource source = kIsWeb
      ? MediaSource.url(Uri.base.resolve(_hour))
      : MediaSource.file(_hour);
  final LongReadMeasure result = await measureLongRead(
    extractor,
    source,
    // ignore: avoid_print
    log: print,
  );
  demoCheckLines(
    'EXTRACT_HOUR',
    result,
    failuresLine: false,
  ).forEach(debugPrint);
  return '${result.report}';
}

Future<String> _runCheck(MediaExtractor extractor) async {
  final ExtractionCheck check = await runExtractionCheck(extractor);
  // One line per file: the iOS and Android logs cut long lines.
  demoCheckLines(
    'EXTRACT_CHECK',
    check,
    style: DemoCheckLineStyle.entryObject,
  ).forEach(debugPrint);
  return check.failures.isEmpty ? 'Check passed.' : check.failures.join('\n');
}

/// An automatic run: started once, its closing text shown when it ends.
class _Outcome extends StatefulWidget {
  const _Outcome(this.run);

  final Future<String> Function() run;

  @override
  State<_Outcome> createState() => _OutcomeState();
}

class _OutcomeState extends State<_Outcome> {
  late final Future<String> _outcome = widget.run();

  @override
  Widget build(BuildContext context) => FutureBuilder<String>(
    future: _outcome,
    builder: (BuildContext context, AsyncSnapshot<String> snapshot) => ListView(
      padding: const EdgeInsets.all(16),
      children: [SelectableText(snapshot.data ?? '')],
    ),
  );
}
