import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:tom_media_demo_kit/tom_media_demo_kit.dart';
import 'package:tom_media_model/tom_media_model.dart' show MediaSource;
import 'package:tom_media_model_store/tom_media_model_store.dart'
    show MediaModel;

import '../checks/catalogue.dart';
import '../checks/test_hour.dart';
import '../platform/sherpa_transcribers.dart';
import '../report/run_report.dart';
import '../services.dart';
import '../session.dart';

/// Every check of the modules as a button, the results of this run, and a
/// button that runs every check one after the other.
class ChecksPage extends StatefulWidget {
  const ChecksPage({
    super.key,
    required this.session,
    required this.services,
    required this.options,
  });

  final DemoSession session;
  final DemoServices services;

  /// What the person chose for the checks (models, the long file), shared
  /// with the guided pages.
  final CheckOptions options;

  @override
  State<ChecksPage> createState() => _ChecksPageState();
}

class _ChecksPageState extends State<ChecksPage> {
  CheckOptions get _options => widget.options;
  String? _running;
  String _saved = '';

  /// Saves the run's report (Markdown and JSON, the device page at the top)
  /// and every check's report (its text, the device text in its header)
  /// to the storage.
  Future<void> _saveReports() async {
    final DemoStorage? storage = widget.services.storage.storage;
    if (storage == null) return;
    setState(() => _saved = 'Saving the reports…');
    String text;
    try {
      Uint8List utf(String s) => Uint8List.fromList(utf8.encode(s));
      final RunReport report = RunReport(widget.session);
      final List<String> where = [
        await storage.save('report.md', utf(report.toMarkdown())),
        await storage.save('report.json', utf(report.toJsonText())),
        for (final Map<String, Object?> c in widget.session.checks)
          await storage.save(
            'check_${c['tag'] ?? c['title']}.txt',
            utf((c['text'] as String?) ?? const JsonEncoder().convert(c)),
          ),
      ];
      text = 'Saved ${where.length} files, the first ${where.first}';
    } on Object catch (e) {
      text = 'Could not save the reports: $e';
    }
    if (mounted) setState(() => _saved = text);
  }

  Future<void> _runAll() async {
    setState(() => _running = 'starting');
    try {
      await runAllChecks(
        widget.services,
        widget.session,
        _options,
        onCheck: (DemoCheck c) {
          if (mounted) setState(() => _running = c.title);
        },
      );
    } finally {
      if (mounted) setState(() => _running = null);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.session, widget.services.storage]),
    builder: (BuildContext context, _) => ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            FilledButton.icon(
              onPressed: _running == null ? _runAll : null,
              icon: const Icon(Icons.playlist_play),
              label: const Text('Run every automatic check'),
            ),
            const SizedBox(width: 12),
            OutlinedButton.icon(
              key: const Key('save-reports'),
              onPressed:
                  widget.services.storage.storage == null ||
                      widget.session.checks.isEmpty
                  ? null
                  : _saveReports,
              icon: const Icon(Icons.cloud_upload_outlined),
              label: const Text('Save the reports'),
            ),
            const SizedBox(width: 12),
            if (_running != null) Expanded(child: Text('Running: $_running')),
          ],
        ),
        if (_saved.isNotEmpty) SelectableText(_saved),
        if (_running != null) const LinearProgressIndicator(),
        const SizedBox(height: 8),
        Text('Checks', style: Theme.of(context).textTheme.titleMedium),
        for (final DemoCheck c in demoChecks)
          if (c.isAvailable(widget.services))
            ListTile(
              key: ValueKey<String>('check-${c.id}'),
              leading: const Icon(Icons.fact_check_outlined),
              title: Text(c.title),
              subtitle: Text(c.description),
              trailing: Text(c.tag, style: const TextStyle(fontSize: 11)),
              onTap: () => unawaited(
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (BuildContext context) => CheckPage(
                      check: c,
                      services: widget.services,
                      session: widget.session,
                      options: _options,
                    ),
                  ),
                ),
              ),
            ),
        const Divider(),
        Text(
          'Results of this run',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (widget.session.checks.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('None yet: a finished check adds its result here.'),
          ),
        for (final Map<String, Object?> r in widget.session.checks.reversed)
          ListTile(
            leading: Icon(
              r['passed'] == true
                  ? Icons.check_circle_outline
                  : Icons.error_outline,
              color: r['passed'] == true ? Colors.green : Colors.red,
            ),
            title: Text('${r['title']}'),
            subtitle: Text(
              '${DateTime.parse(r['at']! as String).toLocal()}'
              '${r['passed'] == true ? '' : ' — ${(r['failures']! as List<Object?>).length} failed'}',
            ),
            trailing: IconButton(
              tooltip: 'Copy the result',
              icon: const Icon(Icons.copy),
              onPressed: () => unawaited(
                Clipboard.setData(ClipboardData(text: '${r['text']}')),
              ),
            ),
          ),
      ],
    ),
  );
}

/// One check on a page of its own: what the person chooses first (the
/// models, the long file), the button, the progress, the figures and the
/// lines.
class CheckPage extends StatelessWidget {
  const CheckPage({
    super.key,
    required this.check,
    required this.services,
    required this.session,
    required this.options,
  });

  final DemoCheck check;
  final DemoServices services;
  final DemoSession session;
  final CheckOptions options;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(check.title)),
    body: DemoCheckPage(
      title: check.title,
      description: check.description,
      device: session.device,
      onReport: session.addReport,
      tag: check.tag,
      lineStyle: check.style,
      failuresLine: check.failuresLine,
      before: switch (check.id) {
        'transcript' => ModelChoice(options: options),
        'hour' => LongFileChoice(options: options),
        _ => null,
      },
      run: (void Function(String) log) => check.run(services, options, log),
    ),
  );
}

/// The sherpa-onnx models the transcript check runs, each with its size
/// and licence: the person chooses before the download.
class ModelChoice extends StatefulWidget {
  const ModelChoice({super.key, required this.options});

  final CheckOptions options;

  @override
  State<ModelChoice> createState() => _ModelChoiceState();
}

class _ModelChoiceState extends State<ModelChoice> {
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final MapEntry<String, MediaModel> m in modelsByName.entries)
        FilterChip(
          key: ValueKey<String>('model-${m.key}'),
          label: Text(
            '${m.key} — ${_megabytes(m.value)} MB, ${m.value.licence}',
          ),
          selected: widget.options.models.contains(m.key),
          onSelected: (bool on) => setState(() {
            widget.options.models = [
              for (final String k in modelsByName.keys)
                if (k == m.key ? on : widget.options.models.contains(k)) k,
            ];
          }),
        ),
    ],
  );

  static String _megabytes(MediaModel model) {
    int bytes = 0;
    for (final d in model.downloads) {
      bytes += d.size;
    }
    return (bytes / 1e6).toStringAsFixed(0);
  }
}

/// Where the long-file check reads from: the test hour written on the
/// device, or a file picked (a phone camera video, a real hour of talk).
class LongFileChoice extends StatefulWidget {
  const LongFileChoice({super.key, required this.options});

  final CheckOptions options;

  @override
  State<LongFileChoice> createState() => _LongFileChoiceState();
}

class _LongFileChoiceState extends State<LongFileChoice> {
  Future<void> _pick() async {
    final List<PlatformFile> picked = await FilePicker.pickFiles(
      type: FileType.media,
    );
    if (picked.isEmpty) return;
    final PlatformFile file = picked.first;
    final String? path = file.path;
    // In a browser the picked file has no path: its bytes are read.
    final MediaSource source = path != null
        ? MediaSource.file(path)
        : MediaSource.bytes(await file.readAsBytes(), name: file.name);
    if (!mounted) return;
    setState(() => widget.options.longFile = source);
  }

  @override
  Widget build(BuildContext context) {
    final MediaSource? f = widget.options.longFile;
    return Wrap(
      spacing: 12,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          f == null
              ? (canGenerateTestHour
                    ? 'Reads the test hour (a 440 Hz tone, written on the '
                          'device first; no video: none of the modules '
                          'encodes video).'
                    : 'Pick a file.')
              : 'Reads $f',
        ),
        OutlinedButton.icon(
          onPressed: _pick,
          icon: const Icon(Icons.folder_open),
          label: const Text('Pick a file'),
        ),
        if (f != null && canGenerateTestHour)
          TextButton(
            onPressed: () => setState(() => widget.options.longFile = null),
            child: const Text('Use the test hour'),
          ),
      ],
    );
  }
}
