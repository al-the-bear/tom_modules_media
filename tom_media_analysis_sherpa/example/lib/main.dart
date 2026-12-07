/// Audio analysis with `tom_media_analysis_dart` and
/// `tom_media_analysis_sherpa`.
///
/// `flutter run` shows a screen: choose a fixture and analyse it — the
/// loudness, the waveform with the speech stretches and the speakers
/// marked under it, the spectrogram, and the sound events (the models are
/// fetched once and stay in the store). With `--dart-define=CHECK=true` it
/// runs the check instead (`check.dart`), printing `ANALYSIS_LOG` per
/// fixture, `ANALYSIS_CHECK <key> {json}` and `ANALYSIS_CHECK_FAILURES [...]`.
/// `--dart-define=MIRROR=<url>` fetches the models from a mirror instead of
/// sherpa-onnx's release (a browser needs one that sends CORS headers);
/// `--dart-define=TRANSCRIPT=true` also joins a transcript (Whisper base)
/// with the speakers; `--dart-define=THREADS=<n>` (default 2) sets the
/// threads the models compute with.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:tom_media_analysis_dart/tom_media_analysis_dart.dart'
    show DartSignalAnalyzer;
import 'package:tom_media_analysis_sherpa/tom_media_analysis_sherpa.dart';
import 'package:tom_media_extract_platform/tom_media_extract_platform.dart'
    show PlatformMediaExtractor;
import 'package:tom_media_ui/tom_media_ui.dart';

import 'check.dart';
import 'store.dart';

const bool _check = bool.fromEnvironment('CHECK');
const String _mirror = String.fromEnvironment('MIRROR');

/// Whether the check also joins a transcript with the speakers.
const bool checkTranscript = bool.fromEnvironment('TRANSCRIPT');

/// The threads the models compute with.
const int checkThreads = int.fromEnvironment('THREADS', defaultValue: 2);

/// The mirror the models come from; null: sherpa-onnx's release.
Uri? get mirror => _mirror.isEmpty ? null : Uri.parse(_mirror);

void main() => runApp(const AnalysisExampleApp());

class AnalysisExampleApp extends StatelessWidget {
  const AnalysisExampleApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Analysis',
    theme: ThemeData(colorSchemeSeed: Colors.indigo),
    home: const AnalysisScreen(),
  );
}

class AnalysisScreen extends StatefulWidget {
  const AnalysisScreen({super.key});

  @override
  State<AnalysisScreen> createState() => _AnalysisScreenState();
}

class _AnalysisScreenState extends State<AnalysisScreen> {
  String _fixture = 'en_two';
  String _status = '';
  bool _busy = false;
  Duration? _tapped;
  AudioAnalysis? _analysis;
  List<TimeSpan> _speech = const [];
  List<SpeakerTurn> _speakers = const [];
  List<SoundEvent> _events = const [];

  @override
  void initState() {
    super.initState();
    if (_check) unawaited(_runCheck());
  }

  Future<void> _runCheck() async {
    setState(() => _status = 'checking');
    final AnalysisCheck check = await runAnalysisCheck(
      mirror: mirror,
      transcript: checkTranscript,
      threads: checkThreads,
      log: (String line) => debugPrint('ANALYSIS_LOG $line'),
    );
    // One line per key: the iOS and Android logs cut long lines.
    for (final MapEntry<String, Object?> e in check.report.entries) {
      debugPrint('ANALYSIS_CHECK ${e.key} ${jsonEncode(e.value)}');
    }
    debugPrint('ANALYSIS_CHECK_FAILURES ${jsonEncode(check.failures)}');
    if (mounted) {
      setState(
        () => _status = check.failures.isEmpty
            ? 'check passed'
            : check.failures.join('\n'),
      );
    }
  }

  Future<void> _analyse() async {
    setState(() {
      _busy = true;
      _analysis = null;
    });
    try {
      final PlatformMediaExtractor extractor = PlatformMediaExtractor();
      final MediaSource source = await fixtureSource(_fixture);
      setState(() => _status = 'measuring');
      final AudioAnalysis analysis = await DartSignalAnalyzer().analyze(
        extractor.audio(
          source,
          format: PcmFormat(sampleRate: 48000, channels: channelsOf(_fixture)),
        ),
      );
      setState(() => _analysis = analysis);
      final MediaModelStore store = await exampleModelStore(mirror: mirror);
      setState(() => _status = 'fetching the models');
      final SherpaEngine engine = await SherpaEngine.start(
        threads: checkThreads,
      );
      final SherpaSpeechDetector detector = SherpaSpeechDetector(
        await store.fetch(sileroVad),
        engine: engine,
      );
      final SherpaSpeakerAnalyzer speakers = SherpaSpeakerAnalyzer(
        segmentation: await store.fetch(
          SherpaAnalysisModels.speakerSegmentation,
        ),
        embedding: await store.fetch(SherpaAnalysisModels.speakerEmbedding),
        engine: engine,
      );
      setState(() => _status = 'finding speech');
      final List<TimeSpan> speech = await detector.detect(
        extractor.audio(source),
      );
      setState(() {
        _speech = speech;
        _status = 'finding who speaks when';
      });
      final List<SpeakerTurn> turns = await speakers.separate(
        extractor.audio(source),
      );
      setState(() => _speakers = turns);
      List<SoundEvent> events = const [];
      String note = '';
      if (engine.tagsSoundEvents) {
        setState(() => _status = 'naming the sounds');
        final SherpaSoundEventAnalyzer tagger = SherpaSoundEventAnalyzer(
          await store.fetch(SherpaAnalysisModels.cedMini),
          engine: engine,
        );
        events = await tagger.tag(extractor.audio(source));
        await tagger.dispose();
      } else {
        note = ' (no sound events here: ${sherpaNoTaggingReason()})';
      }
      await detector.dispose();
      await speakers.dispose();
      setState(() {
        _events = events;
        _status = 'done$note';
      });
    } on MediaException catch (e) {
      setState(() => _status = '${e.message} ${e.detail ?? ''}');
    } finally {
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AudioAnalysis? a = _analysis;
    String figure(double? v, String unit) =>
        v == null ? '–' : '${v.toStringAsFixed(1)} $unit';
    return Scaffold(
      appBar: AppBar(title: const Text('Analysis')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 16,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              DropdownButton<String>(
                value: _fixture,
                items: [
                  for (final String f in fixtures)
                    DropdownMenuItem(value: f, child: Text(f)),
                ],
                onChanged: _busy
                    ? null
                    : (String? f) => setState(() => _fixture = f!),
              ),
              FilledButton(
                onPressed: _busy ? null : _analyse,
                child: const Text('Analyse'),
              ),
            ],
          ),
          if (_busy) const LinearProgressIndicator(),
          Text(
            [_status, if (_tapped != null) 'tapped at $_tapped'].join(' — '),
          ),
          if (a != null) ...[
            const SizedBox(height: 12),
            Text(
              'Integrated ${figure(a.loudness.integrated, 'LUFS')}, '
              'short-term max ${figure(a.loudness.shortTermMax, 'LUFS')}, '
              'range ${figure(a.loudness.range, 'LU')}, '
              'true peak ${figure(a.truePeakDbtp, 'dBTP')}',
            ),
            const SizedBox(height: 8),
            MediaWaveformView(
              waveform: a.waveform!,
              speech: _speech,
              speakers: _speakers,
              position: _tapped,
              onSeek: (Duration at) => setState(() => _tapped = at),
            ),
            const SizedBox(height: 8),
            MediaSpectrogramView(
              spectrogram: a.spectrogram!,
              position: _tapped,
              onSeek: (Duration at) => setState(() => _tapped = at),
            ),
            const SizedBox(height: 8),
            for (final SoundEvent e in _events)
              Text('${e.name}: ${(e.probability * 100).round()} %'),
          ],
        ],
      ),
    );
  }
}

/// Why the browser names no sounds.
String sherpaNoTaggingReason() =>
    'sherpa-onnx\'s WebAssembly build has no audio tagging';
