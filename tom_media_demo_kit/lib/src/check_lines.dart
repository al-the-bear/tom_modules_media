import 'dart:convert';

import 'report.dart';

/// How a check's figures are put on lines, as the terminal runs print them
/// and a by-hand run keeps them.
enum DemoCheckLineStyle {
  /// The whole report on one line: `RECORD_CHECK {json}`.
  whole,

  /// One line per entry, as an object: `EXTRACT_CHECK {"h264_aac.mp4": …}`.
  /// The iOS and Android logs cut long lines, so a check over many files
  /// prints one per file.
  entryObject,

  /// One line per entry, its key before it: `TRANSCRIPT_CHECK whisper-base {…}`.
  keyedEntries,
}

/// The lines a check prints under [tag] (`RECORD_CHECK`, `TRANSCRIPT_CHECK`):
/// its figures in [style], then `<tag>_FAILURES [...]` unless
/// [failuresLine] is false. The examples print these to the terminal and the
/// demo shows and keeps them, so a line from either reads the same.
List<String> demoCheckLines(
  String tag,
  DemoCheckResult result, {
  DemoCheckLineStyle style = DemoCheckLineStyle.whole,
  bool failuresLine = true,
}) => [
  ...switch (style) {
    DemoCheckLineStyle.whole => ['$tag ${jsonEncode(result.report)}'],
    DemoCheckLineStyle.entryObject => [
      for (final MapEntry<String, Object?> e in result.report.entries)
        '$tag ${jsonEncode({e.key: e.value})}',
    ],
    DemoCheckLineStyle.keyedEntries => [
      for (final MapEntry<String, Object?> e in result.report.entries)
        '$tag ${e.key} ${jsonEncode(e.value)}',
    ],
  },
  if (failuresLine) '${tag}_FAILURES ${jsonEncode(result.failures)}',
];
