/// The analysis screen's body: a fixture chosen and analysed, its figures
/// and pictures shown.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_media_analysis/tom_media_analysis.dart';
import 'package:tom_media_analysis_dart/tom_media_analysis_dart.dart'
    show DartSignalAnalyzer;
import 'package:tom_media_extract/tom_media_extract.dart' show MediaExtractor;
import 'package:tom_media_ui/tom_media_ui.dart';

import 'fixtures.dart';
import 'models.dart';
import 'music.dart';

/// Analyses one of the [AnalysisFixtures] on request and shows what came
/// out: the loudness, the waveform with the speech stretches and the
/// speakers marked under it, the spectrogram, and the sound events; a tap
/// on the waveform or the spectrogram marks a time in both; and the tempo
/// and the key, each with its second candidate and its confidence.
///
/// The body only, without a scaffold, so the example and the demo
/// application place it alike. [extractor] decodes the fixture; the signal
/// is measured by `tom_media_analysis_dart`; [musicAnalyzer] makes the
/// tempo and key analyzer; [openModels] opens the analyzers with models for
/// each analysis, which are disposed after it.
class AnalysisView extends StatefulWidget {
  const AnalysisView({
    super.key,
    required this.extractor,
    required this.openModels,
    required this.musicAnalyzer,
    this.initialFixture = 'en_two',
  });

  /// Decodes the fixtures.
  final MediaExtractor extractor;

  /// Opens the speech, speaker and sound-event analyzers.
  final AnalysisModelsOpener openModels;

  /// Makes the tempo and key analyzer.
  final MusicAnalyzerFactory musicAnalyzer;

  /// The fixture chosen at the start, one of [AnalysisFixtures.all].
  final String initialFixture;

  @override
  State<AnalysisView> createState() => _AnalysisViewState();
}

class _AnalysisViewState extends State<AnalysisView> {
  late String _fixture = widget.initialFixture;
  String _status = '';
  bool _busy = false;
  Duration? _tapped;
  AudioAnalysis? _analysis;
  MusicAnalysis? _music;
  List<TimeSpan> _speech = const [];
  List<SpeakerTurn> _speakers = const [];
  List<SoundEvent> _events = const [];

  void _show(void Function() change) {
    if (mounted) setState(change);
  }

  Future<void> _analyse() async {
    setState(() {
      _busy = true;
      _analysis = null;
      _music = null;
    });
    AnalysisModels? models;
    try {
      final MediaExtractor extractor = widget.extractor;
      final MediaSource source = await AnalysisFixtures.source(_fixture);
      _show(() => _status = 'measuring');
      final PcmFormat format = PcmFormat(
        sampleRate: 48000,
        channels: AnalysisFixtures.channelsOf(_fixture),
      );
      final AudioAnalysis analysis = await DartSignalAnalyzer().analyze(
        extractor.audio(source, format: format),
      );
      _show(() {
        _analysis = analysis;
        _status = 'finding the tempo and the key';
      });
      final MediaMusicAnalyzer music = widget.musicAnalyzer();
      final MusicAnalysis figures;
      try {
        figures = await music.analyze(extractor.audio(source, format: format));
      } finally {
        await music.dispose();
      }
      _show(() {
        _music = figures;
        _status = 'fetching the models';
      });
      models = await widget.openModels();
      _show(() => _status = 'finding speech');
      final List<TimeSpan> speech = await models.speech.detect(
        extractor.audio(source),
      );
      _show(() {
        _speech = speech;
        _status = 'finding who speaks when';
      });
      final List<SpeakerTurn> turns = await models.speakers.separate(
        extractor.audio(source),
      );
      _show(() => _speakers = turns);
      List<SoundEvent> events = const [];
      String note = '';
      final MediaCapability tagging = await models.soundEvents.capabilities();
      if (tagging.available) {
        _show(() => _status = 'naming the sounds');
        events = await models.soundEvents.tag(extractor.audio(source));
      } else {
        note = ' (no sound events here: ${tagging.reason})';
      }
      _show(() {
        _events = events;
        _status = 'done$note';
      });
    } on MediaException catch (e) {
      _show(() => _status = '${e.message} ${e.detail ?? ''}');
    } finally {
      await models?.dispose();
      _show(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AudioAnalysis? a = _analysis;
    String figure(double? v, String unit) =>
        v == null ? '–' : '${v.toStringAsFixed(1)} $unit';
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 16,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            DropdownButton<String>(
              value: _fixture,
              items: [
                for (final String f in AnalysisFixtures.all)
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
        Text([_status, if (_tapped != null) 'tapped at $_tapped'].join(' — ')),
        if (a != null) ...[
          const SizedBox(height: 12),
          Text(
            'Integrated ${figure(a.loudness.integrated, 'LUFS')}, '
            'short-term max ${figure(a.loudness.shortTermMax, 'LUFS')}, '
            'range ${figure(a.loudness.range, 'LU')}, '
            'true peak ${figure(a.truePeakDbtp, 'dBTP')}',
          ),
          MusicFiguresView(music: _music),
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
    );
  }
}
