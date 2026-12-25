import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../report.dart';
import 'availability_check.dart';
import 'named_transcriber.dart';
import 'speech_fixture.dart';

/// Runs [runAvailabilityCheck] as soon as it is shown and lists each
/// language's entry as it comes: whether the platform's on-device
/// recognizer takes it here, and what it heard or why it refused.
///
/// For a recognizer whose languages are installed per device (Android's):
/// what it can do is a fact of the device, so the screen states it rather
/// than offering a choice.
class LanguageAvailabilityList extends StatefulWidget {
  const LanguageAvailabilityList({
    super.key,
    required this.open,
    required this.languages,
    this.fixture = SpeechFixture.enClean,
    this.onDone,
  });

  /// Opens the recognizer for a language.
  final TranscriberOpener open;

  /// The languages asked about, BCP 47 tags.
  final List<String> languages;

  /// The fixture each recognizer is given.
  final SpeechFixture fixture;

  /// Told the whole result once every language is through.
  final void Function(DemoCheckResult result)? onDone;

  @override
  State<LanguageAvailabilityList> createState() =>
      _LanguageAvailabilityListState();
}

class _LanguageAvailabilityListState extends State<LanguageAvailabilityList> {
  final Map<String, Object?> _entries = {};
  Object? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_run());
  }

  Future<void> _run() async {
    try {
      final DemoCheckResult result = await runAvailabilityCheck(
        open: widget.open,
        languages: widget.languages,
        fixture: widget.fixture,
        onEntry: (String language, Map<String, Object?> entry) {
          if (mounted) setState(() => _entries[language] = entry);
        },
      );
      widget.onDone?.call(result);
    } on Object catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      for (final MapEntry<String, Object?> e in _entries.entries)
        ListTile(title: Text(e.key), subtitle: Text('${e.value}')),
      if (_error != null)
        Text(
          'The check stopped: $_error',
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        )
      else if (_entries.length < widget.languages.length)
        const Center(child: CircularProgressIndicator()),
    ],
  );
}
