/// Sound and frames out of media files with `tom_media_extract_platform`.
///
/// `flutter run` shows the fixtures: a file's facts, its tone and a strip of
/// thumbnails. With `--dart-define=CHECK=true` it runs the check over every
/// fixture instead and prints `EXTRACT_CHECK {json}` per file and
/// `EXTRACT_CHECK_FAILURES [...]`. With `--dart-define=HOUR=<file>` it reads
/// the sound of a long file whole (in a browser a URL relative to the page)
/// and prints `EXTRACT_HOUR {json}`: the time it took and, in Chrome, the
/// most memory it held.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:tom_media_extract_platform/tom_media_extract_platform.dart';

import 'check.dart';
import 'hour.dart';

const bool _check = bool.fromEnvironment('CHECK');
const String _hour = String.fromEnvironment('HOUR');

void main() => runApp(const ExtractExampleApp());

class ExtractExampleApp extends StatelessWidget {
  const ExtractExampleApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Extraction',
    theme: ThemeData(colorSchemeSeed: Colors.blueGrey),
    home: const ExtractScreen(),
  );
}

class ExtractScreen extends StatefulWidget {
  const ExtractScreen({super.key});

  @override
  State<ExtractScreen> createState() => _ExtractScreenState();
}

class _ExtractScreenState extends State<ExtractScreen> {
  final PlatformMediaExtractor _extractor = PlatformMediaExtractor();
  String _file = fixtures.first;
  String _text = '';
  List<MediaFrame> _strip = [];

  @override
  void initState() {
    super.initState();
    unawaited(
      _hour.isNotEmpty
          ? _runHour()
          : _check
          ? _runCheck()
          : _show(_file),
    );
  }

  Future<void> _runHour() async {
    final MediaSource source = kIsWeb
        ? MediaSource.url(Uri.base.resolve(_hour))
        : MediaSource.file(_hour);
    final Map<String, Object?> result = await measureLongRead(
      _extractor,
      source,
    );
    debugPrint('EXTRACT_HOUR ${jsonEncode(result)}');
    if (mounted) setState(() => _text = '$result');
  }

  Future<void> _runCheck() async {
    final ExtractionCheck check = await runExtractionCheck(_extractor);
    // One line per file: the iOS and Android logs cut long lines.
    for (final MapEntry<String, Object?> entry in check.report.entries) {
      debugPrint('EXTRACT_CHECK ${jsonEncode({entry.key: entry.value})}');
    }
    debugPrint('EXTRACT_CHECK_FAILURES ${jsonEncode(check.failures)}');
    if (mounted) {
      setState(
        () => _text = check.failures.isEmpty
            ? 'Check passed.'
            : check.failures.join('\n'),
      );
    }
  }

  Future<void> _show(String file) async {
    setState(() {
      _file = file;
      _text = 'Reading $file…';
      _strip = [];
    });
    try {
      final ByteData data = await rootBundle.load('assets/fixtures/$file');
      final MediaSource source = MediaSource.bytes(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        name: file,
      );
      final MediaInfo info = await _extractor.info(source);
      final Float32List sound = await samplesOf(
        _extractor.audio(source, duration: const Duration(seconds: 2)),
      );
      final tone = describe(sound, 16000);
      final List<MediaFrame> strip = await _extractor.thumbnails(
        source,
        count: 5,
      );
      setState(() {
        _text =
            '${const JsonEncoder.withIndent('  ').convert(info.toJson())}\n'
            'tone ${tone.frequency.toStringAsFixed(1)} Hz, '
            '${tone.rmsDbfs.toStringAsFixed(1)} dBFS';
        _strip = strip;
      });
    } on MediaException catch (error) {
      setState(() => _text = '${error.message}\n${error.detail ?? ''}');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Extraction')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        DropdownButton<String>(
          value: _file,
          items: [
            for (final f in fixtures)
              DropdownMenuItem(value: f, child: Text(f)),
          ],
          onChanged: (f) => unawaited(_show(f ?? _file)),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 90,
          child: Row(
            children: [
              for (final f in _strip)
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
    ),
  );
}
