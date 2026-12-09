import 'dart:convert';

import 'device.dart';

/// What a check found: its figures and the bounds it missed. Every check of
/// the kit gives one, so the hosts show and file them alike.
abstract interface class DemoCheckResult {
  /// The figures, as JSON (what a by-hand todo copies into its record).
  Map<String, Object?> get report;

  /// One line per bound missed; empty when the check passed.
  List<String> get failures;
}

/// A [DemoCheckResult] held as plain values.
final class DemoCheckValues implements DemoCheckResult {
  DemoCheckValues({Map<String, Object?>? report, List<String>? failures})
    : report = report ?? {},
      failures = failures ?? [];

  @override
  final Map<String, Object?> report;
  @override
  final List<String> failures;
}

/// A check's result with what it ran on: the text a user copies or saves.
final class DemoReport {
  DemoReport({
    required this.title,
    required this.result,
    this.device,
    this.tag,
    this.lines = const [],
    this.elapsed,
    DateTime? at,
  }) : at = at ?? DateTime.now();

  final String title;
  final DemoCheckResult result;
  final DemoDevice? device;

  /// The tag its lines start with (`RECORD_CHECK`), when it has one.
  final String? tag;

  /// The check's lines as the terminal run prints them (`demoCheckLines`).
  final List<String> lines;

  /// How long the check took.
  final Duration? elapsed;
  final DateTime at;

  bool get passed => result.failures.isEmpty;

  Map<String, Object?> toJson() => {
    'title': title,
    'tag': ?tag,
    'at': at.toUtc().toIso8601String(),
    'elapsedMs': ?elapsed?.inMilliseconds,
    'passed': passed,
    'device': ?device?.toJson(),
    'failures': result.failures,
    'lines': lines,
    'report': result.report,
  };

  /// The device first, then the verdict, the failures, the lines and the
  /// figures.
  String toText() => [
    '# $title',
    'At: ${at.toUtc().toIso8601String()}',
    if (elapsed != null)
      'Took: ${(elapsed!.inMilliseconds / 1000).toStringAsFixed(1)} s',
    if (device != null) device!.toText(),
    passed ? 'Result: passed' : 'Result: ${result.failures.length} failed',
    for (final String f in result.failures) '- $f',
    if (lines.isNotEmpty) ...['', ...lines],
    '',
    const JsonEncoder.withIndent('  ').convert(result.report),
  ].join('\n');
}
