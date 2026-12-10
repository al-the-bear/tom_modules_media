/// The automatic checks run without a person: the desktop application
/// started with `--run-checks` runs them, writes the report, prints every
/// line and ends with exit code 0 when all passed, 1 when one failed.
///
/// So a release build itself is checked from a terminal or over SSH:
///
/// ```text
/// tom_media_demo --run-checks
/// tom_media_demo --run-checks=extract,hour,transcript --models=whisper-base
/// tom_media_demo --run-checks --no-platform-recognizers --report-dir=C:\tmp
/// ```
///
/// In a browser the page's address carries the same switches without the
/// dashes, `--save-reports` saving the report through the demo server:
///
/// ```text
/// https://10.8.0.1:47920/?run-checks=transcript,analysis&models=whisper-base&save-reports
/// ```
library;

import 'package:tom_media_demo_kit/tom_media_demo_kit.dart';
import '../report/run_report.dart';
import '../services.dart';
import '../session.dart';
import '../session_store.dart';
import '../report/save_reports.dart';
import 'catalogue.dart';

/// What an unattended run was asked to do.
final class UnattendedRun {
  const UnattendedRun({
    this.checks,
    this.models,
    this.platformRecognizers = true,
    this.reportDir,
    this.saveReports = false,
  });

  /// The run [args] ask for; null when they hold no `--run-checks`.
  ///
  /// - `--run-checks` every automatic check; `--run-checks=a,b` those ids
  ///   (`record`, `camera`, `extract`, `hour`, `transcript`, `apple`,
  ///   `android`, `analysis`, `chain`);
  /// - `--models=whisper-base,parakeet-v3` the transcript check's models;
  /// - `--no-platform-recognizers` Apple's and Android's left out;
  /// - `--report-dir=<folder>` where the report goes instead of the
  ///   application's documents folder;
  /// - `--save-reports` the report saved to the storage too (the Storage
  ///   entry's place; in a browser the demo server's).
  ///
  /// Arguments without `--` are the system's and are left alone. Throws a
  /// [FormatException] for an id, a model or a `--` switch it does not know.
  static UnattendedRun? parse(List<String> args) {
    String? value(String name) {
      for (final String a in args) {
        if (a == '--$name') return '';
        if (a.startsWith('--$name=')) return a.substring(name.length + 3);
      }
      return null;
    }

    final String? checks = value('run-checks');
    // A normal start ignores its arguments: the system adds its own
    // (Xcode's -NSDocumentRevisionsDebugMode, for one).
    if (checks == null) return null;
    for (final String a in args) {
      if (!a.startsWith('--')) continue;
      final String name = a.split('=').first;
      if (!_switches.contains(name)) {
        throw FormatException('unknown switch $name', a);
      }
    }
    final List<String>? ids = _list(checks);
    for (final String id in ids ?? const []) {
      if (!demoChecks.any((DemoCheck c) => c.id == id)) {
        throw FormatException('no check $id', checks);
      }
    }
    final List<String>? models = _list(value('models') ?? '');
    for (final String m in models ?? const []) {
      if (!CheckOptions().models.contains(m)) {
        throw FormatException('no model $m', m);
      }
    }
    final String? dir = value('report-dir');
    return UnattendedRun(
      checks: ids,
      models: models,
      platformRecognizers: value('no-platform-recognizers') == null,
      reportDir: dir == null || dir.isEmpty ? null : dir,
      saveReports: value('save-reports') != null,
    );
  }

  static const Set<String> _switches = {
    '--run-checks',
    '--models',
    '--no-platform-recognizers',
    '--report-dir',
    '--save-reports',
  };

  static List<String>? _list(String text) {
    final List<String> items = [
      for (final String s in text.split(','))
        if (s.trim().isNotEmpty) s.trim(),
    ];
    return items.isEmpty ? null : items;
  }

  /// The check ids to run; null: every automatic one.
  final List<String>? checks;

  /// The transcript check's models; null: all.
  final List<String>? models;
  final bool platformRecognizers;
  final String? reportDir;

  /// Whether the report is saved to the storage too.
  final bool saveReports;

  CheckOptions get options =>
      CheckOptions(models: models, platformRecognizers: platformRecognizers);

  /// Runs the checks into a session of their own (the one kept for the
  /// by-hand runs stays as it was) and writes the report. [out] is told
  /// every line: `DEMO_CHECK_START <id>`, the check's lines,
  /// `DEMO_REPORT <path>`, `DEMO_SAVED <where>` (with [saveReports]),
  /// `DEMO_RESULT <tag> passed|<failures>`, last `DEMO_DONE
  /// passed|failed`. A report that could not be saved fails the run.
  Future<UnattendedOutcome> run(
    DemoServices services,
    DemoDevice device, {
    required void Function(String line) out,
  }) async {
    final DemoSession session = DemoSession(device);
    final List<DemoReport> reports = [];
    for (final DemoCheck c in demoChecks) {
      if (!c.isAvailable(services) || !(checks?.contains(c.id) ?? true)) {
        continue;
      }
      out('DEMO_CHECK_START ${c.id}');
      final DemoReport report = await runCheck(c, services, session, options);
      report.lines.forEach(out);
      reports.add(report);
    }
    final RunReport report = RunReport(session);
    final String? folder = reportDir ?? await reportFolder();
    String? markdown;
    if (folder != null) {
      markdown = await writeReportFile(
        folder,
        '${report.fileStem}.md',
        report.toMarkdown(),
      );
      out('DEMO_REPORT $markdown');
      out(
        'DEMO_REPORT ${await writeReportFile(folder, '${report.fileStem}.json', report.toJsonText())}',
      );
    }
    bool saved = true;
    if (saveReports) {
      final DemoStorage? storage = services.storage.storage;
      if (storage == null) {
        saved = false;
        out('DEMO_SAVED none: this platform has no storage here');
      } else {
        try {
          for (final String where in await saveRunReports(storage, session)) {
            out('DEMO_SAVED $where');
          }
        } on Object catch (e) {
          saved = false;
          out('DEMO_SAVED failed: $e');
        }
      }
    }
    for (final DemoReport r in reports) {
      out('DEMO_RESULT ${r.tag} ${r.passed ? 'passed' : r.result.failures}');
    }
    final UnattendedOutcome outcome = UnattendedOutcome(
      reports,
      report,
      markdown,
      saved: saved,
    );
    out('DEMO_DONE ${outcome.passed ? 'passed' : 'failed'}');
    return outcome;
  }
}

/// What an unattended run left: each check's report, the run's report and
/// where its Markdown was written.
final class UnattendedOutcome {
  const UnattendedOutcome(
    this.reports,
    this.report,
    this.markdownPath, {
    this.saved = true,
  });

  final List<DemoReport> reports;
  final RunReport report;
  final String? markdownPath;

  /// False when the report was to be saved to the storage and was not.
  final bool saved;

  bool get passed => saved && reports.every((DemoReport r) => r.passed);

  /// 0 when every check passed, 1 otherwise.
  int get exitCode => passed ? 0 : 1;
}
