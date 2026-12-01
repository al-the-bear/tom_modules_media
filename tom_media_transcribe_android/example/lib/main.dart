/// Transcripts with Android's speech recognizer over a file, on the device.
///
/// The screen asks whether the on-device recognizer can take English and
/// German here, and transcribes an English fixture where it can. With
/// `--dart-define=CHECK=true` it prints `ANDROID_CHECK {json}`: each
/// locale's capability and, where available, the transcript; where not,
/// that a transcript is refused with the same reason.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:tom_media_transcribe_android/tom_media_transcribe_android.dart';

const bool _check = bool.fromEnvironment('CHECK');

const List<String> locales = ['en-US', 'de-DE'];

void main() => runApp(const AndroidExampleApp());

class AndroidExampleApp extends StatelessWidget {
  const AndroidExampleApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Android transcript',
    theme: ThemeData(colorSchemeSeed: Colors.green),
    home: const AndroidScreen(),
  );
}

class AndroidScreen extends StatefulWidget {
  const AndroidScreen({super.key});

  @override
  State<AndroidScreen> createState() => _AndroidScreenState();
}

class _AndroidScreenState extends State<AndroidScreen> {
  final Map<String, Object?> _report = {};

  @override
  void initState() {
    super.initState();
    unawaited(_run());
  }

  /// Each locale: the capability, then a transcript of the English fixture
  /// (which a refusal must refuse with the same reason).
  Future<void> _run() async {
    for (final String locale in locales) {
      final AndroidTranscriber t = AndroidTranscriber(locale: locale);
      final MediaCapability can = await t.capabilities();
      final Map<String, Object?> entry = {
        'available': can.available,
        if (can.reason != null) 'reason': can.reason,
        if (can.code != null) 'code': can.code!.name,
      };
      try {
        final MediaTranscript transcript = await t.transcribe(
          chunked(await fixtureSamples('en_clean')),
        );
        entry['transcript'] = transcript.toText();
      } on MediaException catch (e) {
        entry['refused'] = '${e.code.name}: ${e.message}';
      }
      setState(() => _report[locale] = entry);
    }
    if (_check) debugPrint('ANDROID_CHECK ${jsonEncode(_report)}');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Android transcript')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        for (final MapEntry<String, Object?> e in _report.entries)
          ListTile(title: Text(e.key), subtitle: Text('${e.value}')),
        if (_report.length < locales.length)
          const Center(child: CircularProgressIndicator()),
      ],
    ),
  );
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
