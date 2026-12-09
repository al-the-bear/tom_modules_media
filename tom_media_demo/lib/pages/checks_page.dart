import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:tom_media_demo_kit/tom_media_demo_kit.dart';

import '../shell.dart';

/// One check the Checks page offers: its title, what it holds the results
/// to, and its page.
final class DemoCheckEntry {
  const DemoCheckEntry({
    required this.title,
    required this.description,
    required this.build,
  });

  final String title;
  final String description;
  final Widget Function(BuildContext context, DemoSession session) build;
}

/// Every check of the modules in one list, and the reports of this run.
class ChecksPage extends StatelessWidget {
  const ChecksPage({super.key, required this.session, required this.checks});

  final DemoSession session;
  final List<DemoCheckEntry> checks;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (BuildContext context, _) => ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Checks', style: Theme.of(context).textTheme.titleMedium),
        for (final DemoCheckEntry c in checks)
          ListTile(
            leading: const Icon(Icons.fact_check_outlined),
            title: Text(c.title),
            subtitle: Text(c.description),
            onTap: () => unawaited(
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (BuildContext context) => Scaffold(
                    appBar: AppBar(title: Text(c.title)),
                    body: c.build(context, session),
                  ),
                ),
              ),
            ),
          ),
        const Divider(),
        Text(
          'Reports of this run',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (session.reports.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('None yet: a finished check adds its report here.'),
          ),
        for (final DemoReport r in session.reports.reversed)
          ListTile(
            leading: Icon(
              r.passed ? Icons.check_circle_outline : Icons.error_outline,
              color: r.passed ? Colors.green : Colors.red,
            ),
            title: Text(r.title),
            subtitle: Text(
              '${r.at.toLocal()}'
              '${r.passed ? '' : ' — ${r.result.failures.length} failed'}',
            ),
            trailing: IconButton(
              tooltip: 'Copy the report',
              icon: const Icon(Icons.copy),
              onPressed: () =>
                  unawaited(Clipboard.setData(ClipboardData(text: r.toText()))),
            ),
          ),
      ],
    ),
  );
}
