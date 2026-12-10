/// The run's reports saved to the storage: what *Save the reports* on the
/// Checks page writes, and what an unattended run with `--save-reports`
/// (`save-reports` in a browser's address) writes.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:tom_media_demo_kit/tom_media_demo_kit.dart';

import '../session.dart';
import 'run_report.dart';

/// Saves [session]'s report (Markdown and JSON, the device page at the top)
/// and every check's report (its text, the device text in its header) to
/// [storage]; answers where each went, in words.
Future<List<String>> saveRunReports(
  DemoStorage storage,
  DemoSession session,
) async {
  Uint8List utf(String s) => Uint8List.fromList(utf8.encode(s));
  final RunReport report = RunReport(session);
  return [
    await storage.save('report.md', utf(report.toMarkdown())),
    await storage.save('report.json', utf(report.toJsonText())),
    for (final Map<String, Object?> c in session.checks)
      await storage.save(
        'check_${c['tag'] ?? c['title']}.txt',
        utf((c['text'] as String?) ?? const JsonEncoder().convert(c)),
      ),
  ];
}
