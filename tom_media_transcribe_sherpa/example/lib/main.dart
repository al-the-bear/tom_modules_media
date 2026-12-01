/// Transcripts with `tom_media_transcribe_sherpa`.
///
/// `flutter run` shows a screen: choose a model and a speech fixture, fetch
/// the model (once; it stays in the store), and see the transcript. With
/// `--dart-define=CHECK=true` it runs the check instead: every fixture
/// through every model of `--dart-define=MODELS=whisper-base,parakeet-v3`
/// (the default), each word error rate held to its bound, printing
/// `TRANSCRIPT_CHECK <model> {json}` per model and
/// `TRANSCRIPT_CHECK_FAILURES [...]`. `--dart-define=MIRROR=<url>` fetches
/// the models from a mirror instead of sherpa-onnx's release (a browser
/// needs one that sends CORS headers). `--dart-define=SPEAKERS=true` also
/// separates the speakers of `en_two`.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:tom_media_transcribe_sherpa/tom_media_transcribe_sherpa.dart';
import 'package:tom_media_ui/tom_media_ui.dart';

import 'check.dart';
import 'store.dart';

const bool _check = bool.fromEnvironment('CHECK');
const String _models = String.fromEnvironment(
  'MODELS',
  defaultValue: 'whisper-base,parakeet-v3',
);
const String _mirror = String.fromEnvironment('MIRROR');

/// The threads a model computes with (`THREADS`, default 4; one is the
/// better choice on a machine busy with other work).
const int checkThreads = int.fromEnvironment('THREADS', defaultValue: 4);

/// Whether the check also separates the speakers of `en_two`.
const bool checkSpeakers = bool.fromEnvironment('SPEAKERS');

/// The models the check runs.
List<String> get checkModels =>
    _models.split(',').map((String m) => m.trim()).toList();

/// The mirror the models come from; null: sherpa-onnx's release.
Uri? get mirror => _mirror.isEmpty ? null : Uri.parse(_mirror);

void main() => runApp(const TranscriptExampleApp());

class TranscriptExampleApp extends StatelessWidget {
  const TranscriptExampleApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Transcript',
    theme: ThemeData(colorSchemeSeed: Colors.teal),
    home: const TranscriptScreen(),
  );
}

class TranscriptScreen extends StatefulWidget {
  const TranscriptScreen({super.key});

  @override
  State<TranscriptScreen> createState() => _TranscriptScreenState();
}

class _TranscriptScreenState extends State<TranscriptScreen> {
  String _model = 'whisper-base';
  String _fixture = fixtures.first;
  String _status = '';
  double? _progress;
  Duration? _tapped;
  MediaTranscript? _transcript;
  TomCancellationSource? _cancel;

  @override
  void initState() {
    super.initState();
    if (_check) unawaited(_runCheck());
  }

  Future<void> _runCheck() async {
    setState(() => _status = 'checking ${checkModels.join(', ')}');
    final TranscriptCheck check = await runTranscriptCheck(
      models: checkModels,
      mirror: mirror,
      speakers: checkSpeakers,
      threads: checkThreads,
      log: (String line) => debugPrint('TRANSCRIPT_LOG $line'),
    );
    // One line per model: the iOS and Android logs cut long lines.
    for (final MapEntry<String, Object?> e in check.report.entries) {
      debugPrint('TRANSCRIPT_CHECK ${e.key} ${jsonEncode(e.value)}');
    }
    debugPrint('TRANSCRIPT_CHECK_FAILURES ${jsonEncode(check.failures)}');
    if (mounted) {
      setState(
        () => _status = check.failures.isEmpty
            ? 'check passed'
            : check.failures.join('\n'),
      );
    }
  }

  Future<void> _transcribe() async {
    final TomCancellationSource cancel = TomCancellationSource();
    setState(() {
      _cancel = cancel;
      _transcript = null;
      _progress = null;
    });
    try {
      final MediaModelStore store = await exampleModelStore(mirror: mirror);
      final LocalModel vad = await store.fetch(sileroVad, cancel: cancel.token);
      final LocalModel model = await store.fetch(
        modelsByName[_model]!,
        cancel: cancel.token,
        onProgress: (ModelProgress p) => setState(() {
          _status = 'fetching $_model';
          _progress = p.fraction;
        }),
      );
      setState(() {
        _status = 'loading $_model';
        _progress = null;
      });
      final SherpaTranscriber transcriber = await SherpaTranscriber.open(
        model,
        vad: vad,
      );
      final Stopwatch clock = Stopwatch()..start();
      final MediaTranscript transcript = await transcriber.transcribe(
        chunked(await fixtureSamples(_fixture)),
        cancel: cancel.token,
        onProgress: (MediaProgress p) =>
            setState(() => _status = 'transcribing: ${p.done.inSeconds} s'),
      );
      await transcriber.dispose();
      setState(() {
        _transcript = transcript;
        _status =
            '${transcript.engine}, ${transcript.language ?? 'language not '
                    'reported'}, ${clock.elapsedMilliseconds} ms';
      });
    } on TomOperationCancelled {
      setState(() => _status = 'cancelled');
    } on MediaException catch (e) {
      setState(() => _status = '${e.message} ${e.detail ?? ''}');
    } finally {
      setState(() {
        _cancel = null;
        _progress = null;
      });
    }
  }

  Future<void> _showLicences() async {
    final MediaModelStore store = await exampleModelStore(mirror: mirror);
    final List<ModelLicence> licences = await store.licences();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Models'),
        content: SingleChildScrollView(
          child: Text(licences.map((l) => l.toText()).join('\n\n')),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool busy = _cancel != null;
    final MediaTranscript? transcript = _transcript;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Transcript'),
        actions: [
          IconButton(
            tooltip: 'Model licences',
            icon: const Icon(Icons.info_outline),
            onPressed: _showLicences,
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Wrap(
              spacing: 16,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                DropdownButton<String>(
                  value: _model,
                  items: [
                    for (final String m in modelsByName.keys)
                      DropdownMenuItem(value: m, child: Text(m)),
                  ],
                  onChanged: busy
                      ? null
                      : (String? m) => setState(() => _model = m!),
                ),
                DropdownButton<String>(
                  value: _fixture,
                  items: [
                    for (final String f in fixtures)
                      DropdownMenuItem(value: f, child: Text(f)),
                  ],
                  onChanged: busy
                      ? null
                      : (String? f) => setState(() => _fixture = f!),
                ),
                FilledButton(
                  onPressed: busy ? () => _cancel?.cancel() : _transcribe,
                  child: Text(busy ? 'Cancel' : 'Transcribe'),
                ),
              ],
            ),
          ),
          if (busy) LinearProgressIndicator(value: _progress),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              [_status, if (_tapped != null) 'tapped at $_tapped'].join(' — '),
            ),
          ),
          const Divider(),
          Expanded(
            child: transcript == null
                ? const SizedBox.shrink()
                : MediaTranscriptView(
                    transcript: transcript,
                    onSeek: (Duration at) => setState(() => _tapped = at),
                  ),
          ),
        ],
      ),
    );
  }
}
