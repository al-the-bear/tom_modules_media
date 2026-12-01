/// Reading a long file whole: the time it takes and the memory it holds.
library;

import 'dart:async';

import 'package:tom_media_extract_platform/tom_media_extract_platform.dart';

import 'memory.dart';

/// Reads the sound of [source] whole at 16 kHz mono, chunk by chunk, and
/// answers the seconds of sound, the seconds it took, and the most memory
/// the browser's scripts held while it ran (where it tells).
Future<Map<String, Object?>> measureLongRead(
  MediaExtractor extractor,
  MediaSource source,
) async {
  final Stopwatch clock = Stopwatch()..start();
  final int? before = usedHeapBytes;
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
        // ignore: avoid_print
        print(
          'EXTRACT_HOUR_PROGRESS ${lastPercent.toInt()} % '
          'after ${clock.elapsed.inSeconds} s',
        );
      }
    },
  )) {
    frames += chunk.samples.length;
    chunks++;
    final int? now = usedHeapBytes;
    if (now != null && (peak == null || now > peak)) peak = now;
  }
  clock.stop();
  return {
    'soundSeconds': frames / 16000,
    'chunks': chunks,
    'elapsedSeconds': clock.elapsedMilliseconds / 1000,
    'heapBeforeMb': before == null ? null : before / 1048576,
    'heapPeakMb': peak == null ? null : peak / 1048576,
  };
}
