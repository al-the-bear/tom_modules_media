import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:share_plus/share_plus.dart';

import '../report/run_report.dart';
import '../session.dart';
import '../session_store.dart';

/// The device's report: saved to the app's documents folder as Markdown and
/// JSON, shared through the platform's share sheet, copied.
class ReportPage extends StatefulWidget {
  const ReportPage({super.key, required this.session});

  final DemoSession session;

  @override
  State<ReportPage> createState() => _ReportPageState();
}

class _ReportPageState extends State<ReportPage> {
  String? _status;

  /// Writes both files; their paths, or null where there is no folder.
  Future<List<String>?> _save(RunReport report) async {
    final String? folder = await reportFolder();
    if (folder == null) return null;
    return [
      await writeReportFile(
        folder,
        '${report.fileStem}.md',
        report.toMarkdown(),
      ),
      await writeReportFile(
        folder,
        '${report.fileStem}.json',
        report.toJsonText(),
      ),
    ];
  }

  Future<void> _saveNow() async {
    final List<String>? paths = await _save(RunReport(widget.session));
    setState(
      () => _status = paths == null
          ? 'This platform has no documents folder: share or copy instead.'
          : 'Saved: ${paths.join(', ')}',
    );
  }

  Future<void> _share(Rect? origin) async {
    final RunReport report = RunReport(widget.session);
    final List<String>? paths = await _save(report);
    await SharePlus.instance.share(
      ShareParams(
        title: 'Tom Media Demo report',
        subject: report.fileStem,
        text: paths == null ? report.toMarkdown() : null,
        files: paths == null ? null : [for (final String p in paths) XFile(p)],
        sharePositionOrigin: origin,
      ),
    );
    if (mounted) setState(() => _status = 'Shared ${report.fileStem}.');
  }

  Future<void> _copy() async {
    await Clipboard.setData(
      ClipboardData(text: RunReport(widget.session).toMarkdown()),
    );
    if (mounted) setState(() => _status = 'Copied the report (Markdown).');
  }

  Future<void> _clear() async {
    final bool? sure = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Start a new run?'),
        content: const Text(
          'Forgets every check result and note of this run on this device. '
          'Save or share the report first.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Start a new run'),
          ),
        ],
      ),
    );
    if (sure ?? false) widget.session.clear();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.session,
    builder: (BuildContext context, _) {
      final String markdown = RunReport(widget.session).toMarkdown();
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: _saveNow,
                icon: const Icon(Icons.save_alt),
                label: const Text('Save'),
              ),
              Builder(
                builder: (BuildContext context) => FilledButton.tonalIcon(
                  onPressed: () {
                    final RenderBox? box =
                        context.findRenderObject() as RenderBox?;
                    unawaited(
                      _share(
                        box == null
                            ? null
                            : box.localToGlobal(Offset.zero) & box.size,
                      ),
                    );
                  },
                  icon: const Icon(Icons.ios_share),
                  label: const Text('Share'),
                ),
              ),
              OutlinedButton.icon(
                onPressed: _copy,
                icon: const Icon(Icons.copy),
                label: const Text('Copy'),
              ),
              TextButton.icon(
                onPressed: _clear,
                icon: const Icon(Icons.restart_alt),
                label: const Text('Start a new run'),
              ),
            ],
          ),
          if (_status != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: SelectableText(_status!),
            ),
          const Divider(),
          SelectableText(
            markdown,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          ),
        ],
      );
    },
  );
}
