/// The check of the chain started as an application: it runs at once and
/// shows its outcome, for a run nobody drives (`--dart-define=CHECK=true`).
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'check.dart';
import 'platform.dart';

/// Runs [runChainCheck] on [platform] as soon as it is shown and shows the
/// failures, or that it passed; [onFinished] is told the verdict (a host
/// ends the application with it). A check that throws is shown as failed.
///
/// A by-hand run with a report to copy is `DemoCheckPage` with
/// [runChainCheck] as its `run`.
class ChainCheckScreen extends StatefulWidget {
  const ChainCheckScreen({
    required this.platform,
    this.settings = const ChainCheckSettings(),
    this.onFinished,
    super.key,
  });

  final ChainPlatform platform;
  final ChainCheckSettings settings;

  /// Told whether the check passed, once it ended.
  final void Function(bool passed)? onFinished;

  @override
  State<ChainCheckScreen> createState() => _ChainCheckScreenState();
}

class _ChainCheckScreenState extends State<ChainCheckScreen> {
  String _outcome = 'Checking the chain…';

  @override
  void initState() {
    super.initState();
    unawaited(_run());
  }

  Future<void> _run() async {
    String outcome;
    bool passed = false;
    try {
      final ChainCheckResult result = await runChainCheck(
        widget.platform,
        settings: widget.settings,
      );
      passed = result.passed;
      outcome = passed ? 'Check passed.' : result.failures.join('\n');
    } on Object catch (e, stack) {
      debugPrint('EXAMPLE_CHECK_FAILURES ["the check threw: $e"]\n$stack');
      outcome = 'The check threw: $e';
    }
    if (mounted) setState(() => _outcome = outcome);
    widget.onFinished?.call(passed);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Chain check')),
    body: Padding(
      padding: const EdgeInsets.all(16),
      child: SelectableText(_outcome),
    ),
  );
}
