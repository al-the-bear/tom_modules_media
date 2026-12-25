/// A screen's body showing what an extractor reads out of a fixture.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:tom_media_extract/tom_media_extract.dart';

import 'fixtures.dart';
import 'signal.dart';

/// Picks an extraction fixture and shows what [extractor] reads out of it:
/// the file's facts, the tone of its first two seconds and a strip of five
/// thumbnails. A refusal shows the platform's reason.
///
/// The body of a screen, without a scaffold, so an example and the demo
/// application place it alike; the host passes in the extractor it has.
class ExtractFixtureView extends StatefulWidget {
  const ExtractFixtureView({
    super.key,
    required this.extractor,
    this.initialFixture,
  });

  /// The extractor the fixtures are read with.
  final MediaExtractor extractor;

  /// The fixture shown first; the first of [extractFixtures] when null.
  final String? initialFixture;

  @override
  State<ExtractFixtureView> createState() => _ExtractFixtureViewState();
}

class _ExtractFixtureViewState extends State<ExtractFixtureView> {
  late String _file = widget.initialFixture ?? extractFixtures.first;
  String _text = '';
  List<MediaFrame> _strip = [];

  @override
  void initState() {
    super.initState();
    unawaited(_show(_file));
  }

  Future<void> _show(String file) async {
    setState(() {
      _file = file;
      _text = 'Reading $file…';
      _strip = [];
    });
    final MediaExtractor extractor = widget.extractor;
    try {
      final MediaSource source = await loadExtractFixture(file);
      final MediaInfo info = await extractor.info(source);
      final Float32List sound = await samplesOf(
        extractor.audio(source, duration: const Duration(seconds: 2)),
      );
      final tone = toneOf(sound, 16000);
      final List<MediaFrame> strip = await extractor.thumbnails(
        source,
        count: 5,
      );
      if (!mounted || file != _file) return;
      setState(() {
        _text =
            '${const JsonEncoder.withIndent('  ').convert(info.toJson())}\n'
            'tone ${tone.frequency.toStringAsFixed(1)} Hz, '
            '${tone.rmsDbfs.toStringAsFixed(1)} dBFS';
        _strip = strip;
      });
    } on MediaException catch (error) {
      if (!mounted || file != _file) return;
      setState(() => _text = '${error.message}\n${error.detail ?? ''}');
    }
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      DropdownButton<String>(
        value: _file,
        items: [
          for (final String f in extractFixtures)
            DropdownMenuItem(value: f, child: Text(f)),
        ],
        onChanged: (String? f) => unawaited(_show(f ?? _file)),
      ),
      const SizedBox(height: 12),
      SizedBox(
        height: 90,
        child: Row(
          children: [
            for (final MediaFrame f in _strip)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Image.memory(f.bytes, height: 90),
              ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      SelectableText(_text),
    ],
  );
}
