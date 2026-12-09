/// Reading a long file whole: the time it takes and the memory it holds.
library;

import 'dart:async';

import 'package:tom_media_extract/tom_media_extract.dart';

import '../report.dart';
import 'memory.dart';

/// What reading a long file whole cost: the figures in [report]
/// (`soundSeconds`, `chunks`, `elapsedSeconds`, `memory`,
/// `memoryBeforeMb`, `memoryPeakMb`). It holds the figures to no bound, so [failures] is
/// empty; the figures are compared by hand across devices.
final class LongReadMeasure implements DemoCheckResult {
  LongReadMeasure._(this.report);

  @override
  final Map<String, Object?> report;

  @override
  List<String> get failures => const [];
}

/// Reads the sound of [source] whole at 16 kHz mono with [extractor], chunk
/// by chunk, and measures the seconds of sound, the seconds it took, and
/// the most memory held while it ran — the process's resident set
/// natively, the script heap in Chrome, null in a browser that does not
/// tell; `memory` names which: whether an extractor streams an hour or
/// holds it.
///
/// [log] is told every further 10 % of the file as
/// `EXTRACT_HOUR_PROGRESS <n> % after <s> s`.
Future<LongReadMeasure> measureLongRead(
  MediaExtractor extractor,
  MediaSource source, {
  void Function(String line)? log,
}) async {
  final Stopwatch clock = Stopwatch()..start();
  final int? before = usedMemoryBytes;
  int? peak = before;
  int frames = 0;
  int chunks = 0;
  double lastPercent = -1;
  await for (final AudioChunk chunk in extractor.audio(
    source,
    onProgress: (MediaProgress progress) {
      final double? fraction = progress.fraction;
      if (fraction != null && fraction * 100 >= lastPercent + 10) {
        lastPercent = (fraction * 100).floorToDouble();
        log?.call(
          'EXTRACT_HOUR_PROGRESS ${lastPercent.toInt()} % '
          'after ${clock.elapsed.inSeconds} s',
        );
      }
    },
  )) {
    frames += chunk.samples.length;
    chunks++;
    final int? now = usedMemoryBytes;
    if (now != null && (peak == null || now > peak)) peak = now;
  }
  clock.stop();
  return LongReadMeasure._({
    'soundSeconds': frames / 16000,
    'chunks': chunks,
    'elapsedSeconds': clock.elapsedMilliseconds / 1000,
    'memory': memoryMeasure,
    'memoryBeforeMb': before == null ? null : (before / 1048576).round(),
    'memoryPeakMb': peak == null ? null : (peak / 1048576).round(),
  });
}
