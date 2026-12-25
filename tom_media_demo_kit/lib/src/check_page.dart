import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import 'check_lines.dart';
import 'device.dart';
import 'report.dart';

/// Runs one check: what it is, a button to start it, its progress line by
/// line as [run] tells it, and the report with the device at its top, to
/// copy. [onReport] is told each finished report (the demo saves them).
class DemoCheckPage extends StatefulWidget {
  const DemoCheckPage({
    super.key,
    required this.title,
    required this.description,
    required this.run,
    this.device,
    this.onReport,
    this.tag,
    this.lineStyle = DemoCheckLineStyle.whole,
    this.failuresLine = true,
    this.before,
  });

  final String title;

  /// The tag of the check's lines (`RECORD_CHECK`): shown, and kept in the
  /// report, as the terminal run prints them. None: no lines.
  final String? tag;
  final DemoCheckLineStyle lineStyle;
  final bool failuresLine;

  /// What the person sets before running it (the models of a transcript
  /// check), shown above the button.
  final Widget? before;

  /// What the check does and what it holds the results to.
  final String description;

  /// Runs the check, telling [log] each step as it goes.
  final Future<DemoCheckResult> Function(void Function(String line) log) run;
  final DemoDevice? device;
  final void Function(DemoReport report)? onReport;

  @override
  State<DemoCheckPage> createState() => _DemoCheckPageState();
}

class _DemoCheckPageState extends State<DemoCheckPage> {
  final List<String> _log = [];
  DemoReport? _report;
  Object? _error;
  bool _running = false;

  Future<void> _start() async {
    setState(() {
      _running = true;
      _log.clear();
      _report = null;
      _error = null;
    });
    try {
      final Stopwatch clock = Stopwatch()..start();
      final DemoCheckResult result = await widget.run((String line) {
        if (mounted) setState(() => _log.add(line));
      });
      final String? tag = widget.tag;
      final DemoReport report = DemoReport(
        title: widget.title,
        result: result,
        device: widget.device,
        tag: tag,
        lines: tag == null
            ? const []
            : demoCheckLines(
                tag,
                result,
                style: widget.lineStyle,
                failuresLine: widget.failuresLine,
              ),
        elapsed: clock.elapsed,
      );
      widget.onReport?.call(report);
      if (mounted) setState(() => _report = report);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final DemoReport? report = _report;
    final ThemeData theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(widget.description),
        const SizedBox(height: 12),
        if (widget.before != null) ...[
          widget.before!,
          const SizedBox(height: 12),
        ],
        Row(
          children: [
            FilledButton.icon(
              onPressed: _running ? null : _start,
              icon: const Icon(Icons.play_arrow),
              label: Text(_running ? 'Running…' : 'Run the check'),
            ),
            const SizedBox(width: 12),
            if (report != null)
              OutlinedButton.icon(
                onPressed: () => unawaited(
                  Clipboard.setData(ClipboardData(text: report.toText())),
                ),
                icon: const Icon(Icons.copy),
                label: const Text('Copy the report'),
              ),
          ],
        ),
        if (_running) const LinearProgressIndicator(),
        const SizedBox(height: 12),
        for (final String line in _log)
          Text(line, style: theme.textTheme.bodySmall),
        if (_error != null)
          Text(
            'The check stopped: $_error',
            style: TextStyle(color: theme.colorScheme.error),
          ),
        if (report != null) ...[
          const Divider(),
          Text(
            report.passed
                ? 'Passed'
                : 'Failed: ${report.result.failures.length}',
            style: theme.textTheme.titleMedium?.copyWith(
              color: report.passed ? Colors.green : theme.colorScheme.error,
            ),
          ),
          if (report.lines.isNotEmpty) ...[
            Row(
              children: [
                Text('Lines', style: theme.textTheme.titleSmall),
                IconButton(
                  tooltip: 'Copy the lines',
                  icon: const Icon(Icons.copy, size: 18),
                  onPressed: () => unawaited(
                    Clipboard.setData(
                      ClipboardData(text: report.lines.join('\n')),
                    ),
                  ),
                ),
              ],
            ),
            SelectableText(
              report.lines.join('\n'),
              style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
            ),
            const Divider(),
          ],
          SelectableText(
            report.toText(),
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          ),
        ],
      ],
    );
  }
}
