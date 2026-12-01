/// Transcripts with Apple's Speech framework, on the device.
///
/// The screen transcribes a speech fixture with the recognizer of its
/// language and shows the transcript and its word error rate. With
/// `--dart-define=CHECK=true` it runs every fixture at start, holds each
/// word error rate to its bound, and writes the report to
/// `apple_check.json` in the application's support folder (an application
/// started from the Finder or `open` has no console), printing it as well.
///
/// macOS shows the Speech Recognition permission dialog only to an
/// application started as one: build it (`flutter build macos`) and start
/// it with `open`. Dictation must be on in System Settings.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';
import 'package:tom_media_transcribe_apple/tom_media_transcribe_apple.dart';

const bool _check = bool.fromEnvironment('CHECK');

/// The fixtures with their locale and the highest word error rate allowed,
/// the measured value plus three points, in percent.
const Map<String, (String, int)> fixtures = {
  'en_clean': ('en-US', 14),
  'en_noisy': ('en-US', 31),
  'en_two': ('en-US', 21),
  'de_clean': ('de-DE', 17),
  'de_noisy': ('de-DE', 33),
  'de_two': ('de-DE', 44),
};

void main() => runApp(const AppleExampleApp());

class AppleExampleApp extends StatelessWidget {
  const AppleExampleApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Apple transcript',
    theme: ThemeData(colorSchemeSeed: Colors.indigo),
    home: const AppleScreen(),
  );
}

class AppleScreen extends StatefulWidget {
  const AppleScreen({super.key});

  @override
  State<AppleScreen> createState() => _AppleScreenState();
}

class _AppleScreenState extends State<AppleScreen> {
  String _fixture = fixtures.keys.first;
  String _status = '';
  MediaTranscript? _transcript;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (_check) unawaited(_runCheck());
  }

  Future<({MediaTranscript transcript, double wer})> _run(String name) async {
    final AppleTranscriber transcriber = AppleTranscriber(
      locale: fixtures[name]!.$1,
    );
    final MediaCapability can = await transcriber.capabilities();
    if (!can.available) throw MediaUnavailable(can.reason ?? 'unavailable');
    final MediaTranscript transcript = await transcriber.transcribe(
      chunked(await fixtureSamples(name)),
    );
    final String reference = await rootBundle.loadString(
      'assets/speech/$name.txt',
    );
    return (
      transcript: transcript,
      wer: wordErrorRate(reference, transcript.toText()),
    );
  }

  Future<void> _runCheck() async {
    final Map<String, Object?> report = {};
    final List<String> failures = [];
    for (final String name in fixtures.keys) {
      setState(() => _status = 'checking $name');
      try {
        final Stopwatch clock = Stopwatch()..start();
        final result = await _run(name);
        final int bound = fixtures[name]!.$2;
        report[name] = {
          'wer': (result.wer * 1000).round() / 10,
          'bound': bound,
          'ms': clock.elapsedMilliseconds,
          'segments': result.transcript.segments.length,
          'words': result.transcript.segments.fold<int>(
            0,
            (int n, TranscriptSegment s) => n + s.words.length,
          ),
        };
        if (result.wer * 100 > bound) {
          failures.add('$name: WER ${report[name]} above $bound %');
        }
      } on Object catch (e) {
        report[name] = '$e';
        failures.add('$name: $e');
      }
    }
    report['failures'] = failures;
    final String json = jsonEncode(report);
    debugPrint('APPLE_CHECK $json');
    final Directory support = await getApplicationSupportDirectory();
    await File('${support.path}/apple_check.json').writeAsString(json);
    setState(() => _status = failures.isEmpty ? 'check passed' : '$failures');
  }

  Future<void> _transcribe() async {
    setState(() {
      _busy = true;
      _status = 'transcribing $_fixture';
      _transcript = null;
    });
    try {
      final result = await _run(_fixture);
      setState(() {
        _transcript = result.transcript;
        _status = 'word error rate ${(result.wer * 100).toStringAsFixed(1)} %';
      });
    } on MediaException catch (e) {
      setState(() => _status = '${e.message} ${e.detail ?? ''}');
    } finally {
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final MediaTranscript? transcript = _transcript;
    return Scaffold(
      appBar: AppBar(title: const Text('Apple transcript')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                DropdownButton<String>(
                  value: _fixture,
                  items: [
                    for (final String f in fixtures.keys)
                      DropdownMenuItem(value: f, child: Text(f)),
                  ],
                  onChanged: _busy
                      ? null
                      : (String? f) => setState(() => _fixture = f!),
                ),
                const SizedBox(width: 16),
                FilledButton(
                  onPressed: _busy ? null : _transcribe,
                  child: const Text('Transcribe'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(_status),
            const Divider(),
            if (transcript != null)
              Expanded(
                child: ListView(
                  children: [
                    for (final TranscriptSegment s in transcript.segments)
                      ListTile(
                        leading: Text('${s.start.inSeconds} s'),
                        title: Text(s.text),
                        subtitle: Text(
                          'confidence ${s.confidence?.toStringAsFixed(2)}',
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A fixture's samples (`assets/speech/<name>.wav`, 16 kHz mono).
Future<Float32List> fixtureSamples(String name) async {
  final ByteData wav = await rootBundle.load('assets/speech/$name.wav');
  int at = 12;
  while (at + 8 <= wav.lengthInBytes) {
    final String id = String.fromCharCodes(
      wav.buffer.asUint8List(wav.offsetInBytes + at, 4),
    );
    final int size = wav.getUint32(at + 4, Endian.little);
    if (id == 'data') {
      final Float32List out = Float32List(size ~/ 2);
      for (int i = 0; i < out.length; i++) {
        out[i] = wav.getInt16(at + 8 + i * 2, Endian.little) / 32768;
      }
      return out;
    }
    at += 8 + size + (size & 1);
  }
  throw StateError('$name.wav has no data chunk');
}

Stream<AudioChunk> chunked(Float32List samples) async* {
  for (int at = 0; at < samples.length; at += 16000) {
    yield AudioChunk(
      format: PcmFormat.speech,
      samples: Float32List.sublistView(
        samples,
        at,
        math.min(samples.length, at + 16000),
      ),
      start: PcmFormat.speech.durationOf(at),
    );
  }
}

List<String> _words(String text) => text
    .toLowerCase()
    .replaceAll(RegExp(r"[^\p{L}\p{N}']+", unicode: true), ' ')
    .split(RegExp(r'\s+'))
    .where((String w) => w.isNotEmpty)
    .toList();

/// Word error rate: substitutions, deletions and insertions over the words
/// of the reference.
double wordErrorRate(String reference, String hypothesis) {
  final List<String> r = _words(reference);
  final List<String> h = _words(hypothesis);
  List<int> previous = List<int>.generate(h.length + 1, (int i) => i);
  for (int i = 1; i <= r.length; i++) {
    final List<int> current = List<int>.filled(h.length + 1, 0)..[0] = i;
    for (int j = 1; j <= h.length; j++) {
      current[j] = math.min(
        math.min(previous[j] + 1, current[j - 1] + 1),
        previous[j - 1] + (r[i - 1] == h[j - 1] ? 0 : 1),
      );
    }
    previous = current;
  }
  return r.isEmpty ? 0 : previous[h.length] / r.length;
}
