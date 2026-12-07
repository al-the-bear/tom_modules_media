/// The Tom media modules working together, the way an application uses
/// them: record a video or sound (or take the sample video), extract its
/// sound and a frame strip, transcribe it with every engine the platform has
/// and compare them side by side, analyse it, show waveform, spectrogram and
/// transcript, and export the transcript as SRT and WebVTT.
///
/// `--dart-define=CHECK=true` runs the check of the whole chain instead
/// (`check.dart`); `MIRROR` names a mirror of the models' release files
/// (a browser needs one), `THREADS` the engine's threads, `EXIT=true` ends
/// the application after the check (with 1 when it failed).
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tom_media_analysis_sherpa/tom_media_analysis_sherpa.dart';
import 'package:tom_media_transcribe/tom_media_transcribe.dart'
    show TranscriberDescription;
import 'package:tom_media_ui/tom_media_ui.dart';

import 'chain.dart';
import 'check.dart';
import 'platform.dart';
import 'recorders.dart';

const bool _check = bool.fromEnvironment('CHECK');

void main() => runApp(const MediaExampleApp());

class MediaExampleApp extends StatelessWidget {
  const MediaExampleApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Tom media',
    theme: ThemeData(colorSchemeSeed: Colors.indigo),
    home: _check ? const CheckScreen() : ChainScreen(),
  );
}

/// Runs the check and shows its outcome.
class CheckScreen extends StatefulWidget {
  const CheckScreen({super.key});

  @override
  State<CheckScreen> createState() => _CheckScreenState();
}

class _CheckScreenState extends State<CheckScreen> {
  String _outcome = 'Checking the chain…';

  @override
  void initState() {
    super.initState();
    unawaited(_run());
  }

  Future<void> _run() async {
    String outcome;
    try {
      final List<String> failures = await runChainCheck(
        CheckSettings.fromEnvironment(),
      );
      outcome = failures.isEmpty ? 'Check passed.' : failures.join('\n');
    } on Object catch (e, stack) {
      debugPrint('EXAMPLE_CHECK_FAILURES ["the check threw: $e"]\n$stack');
      outcome = 'The check threw: $e';
    }
    if (mounted) setState(() => _outcome = outcome);
    if (const bool.fromEnvironment('EXIT')) {
      exitApp(outcome == 'Check passed.' ? 0 : 1);
    }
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

enum _Source { sample, audio, video, file }

/// The chain on one screen, top to bottom.
class ChainScreen extends StatefulWidget {
  ChainScreen({List<EngineOption>? engines, super.key})
    : engines = engines ?? MediaChain.engines;

  /// The transcript engines offered; every one the example knows unless a
  /// test narrows them.
  final List<EngineOption> engines;

  @override
  State<ChainScreen> createState() => _ChainScreenState();
}

class _ChainScreenState extends State<ChainScreen> {
  MediaChain? _chain;
  String? _chainError;
  _Source _sourceKind = _Source.sample;
  final TextEditingController _path = TextEditingController();
  ({String folder, List<String> files})? _inbox;

  Extraction? _extraction;
  String _status = '';
  double? _progress;
  TomCancellationSource? _cancel;

  String _locale = 'en-US';
  final Map<String, bool> _ready = {};
  final Map<String, double?> _fetching = {};
  final List<EngineResult> _results = [];
  String? _chosen;

  int? _speakers;
  ChainAnalysis? _analysis;
  Duration? _position;

  @override
  void initState() {
    super.initState();
    unawaited(_open());
  }

  Future<void> _open() async {
    const String mirror = String.fromEnvironment('MIRROR');
    try {
      final MediaChain chain = await MediaChain.open(
        mirror: mirror.isEmpty ? null : Uri.parse(mirror),
        threads: const int.fromEnvironment('THREADS', defaultValue: 2),
      );
      if (!mounted) {
        await chain.dispose();
        return;
      }
      setState(() => _chain = chain);
      await _refreshReady();
    } on MediaException catch (e) {
      if (mounted) setState(() => _chainError = e.message);
    }
  }

  Future<void> _refreshReady() async {
    for (final EngineOption o in widget.engines) {
      final bool ready = await _chain!.isReady(o);
      if (mounted) setState(() => _ready[o.id] = ready);
    }
  }

  @override
  void dispose() {
    _cancel?.cancel();
    _path.dispose();
    unawaited(_chain?.dispose());
    super.dispose();
  }

  // ---- steps ---------------------------------------------------------------

  /// Runs [step] with a cancellation source and a status line; a failure
  /// becomes the status.
  Future<void> _busy(
    String what,
    Future<void> Function(TomCancellationToken cancel) step,
  ) async {
    final TomCancellationSource cancel = TomCancellationSource();
    final Stopwatch clock = Stopwatch()..start();
    setState(() {
      _cancel = cancel;
      _status = what;
      _progress = null;
    });
    try {
      await step(cancel.token);
      // How long a step took is what a long file is tried for.
      final String seconds = (clock.elapsedMilliseconds / 1000).toStringAsFixed(
        1,
      );
      if (mounted) setState(() => _status = '$what done in $seconds s.');
    } on TomOperationCancelled {
      if (mounted) setState(() => _status = 'Cancelled.');
    } on MediaException catch (e) {
      if (mounted) {
        setState(() => _status = [e.message, ?e.detail].join(' '));
      }
    } finally {
      if (mounted) {
        setState(() {
          _cancel = null;
          _progress = null;
        });
      }
    }
  }

  void _onProgress(MediaProgress p) {
    if (mounted) setState(() => _progress = p.fraction);
  }

  Future<void> _useSample() async {
    final ByteData data = await rootBundle.load(
      'assets/fixtures/speech_two.mp4',
    );
    await _extract(
      MediaSource.bytes(data.buffer.asUint8List(), name: 'speech_two.mp4'),
    );
  }

  /// A path on this device, or a URL (in the browser relative to the page).
  MediaSource _typedSource(String text) {
    final Uri? uri = Uri.tryParse(text);
    if (kIsWeb) return MediaSource.url(Uri.base.resolve(text));
    if (uri != null && (uri.scheme == 'http' || uri.scheme == 'https')) {
      return MediaSource.url(uri);
    }
    return MediaSource.file(text);
  }

  Future<void> _extract(MediaSource source) => _busy(
    'Extracting the sound and the frames…',
    (TomCancellationToken cancel) async {
      setState(() {
        _extraction = null;
        _results.clear();
        _chosen = null;
        _analysis = null;
        _position = null;
      });
      final Extraction extraction = await _chain!.extract(
        source,
        onProgress: _onProgress,
        cancel: cancel,
      );
      if (mounted) setState(() => _extraction = extraction);
    },
  );

  Future<void> _fetch(EngineOption option) async {
    setState(() => _fetching[option.id] = 0);
    try {
      await _chain!.store.fetch(
        option.model!,
        onProgress: (ModelProgress p) {
          if (mounted) setState(() => _fetching[option.id] = p.fraction);
        },
      );
    } on MediaException catch (e) {
      if (mounted) setState(() => _status = e.message);
    }
    if (mounted) setState(() => _fetching.remove(option.id));
    await _refreshReady();
  }

  Future<void> _transcribeAll() =>
      _busy('Transcribing…', (TomCancellationToken cancel) async {
        setState(() {
          _results.clear();
          _chosen = null;
        });
        for (final EngineOption option in widget.engines) {
          setState(() => _status = 'Transcribing with ${option.title}…');
          final EngineResult result = await _chain!.transcribe(
            option,
            _extraction!,
            locale: _locale,
            onProgress: _onProgress,
            cancel: cancel,
          );
          if (!mounted) return;
          setState(() {
            _results.add(result);
            if (_chosen == null && result.transcript != null) {
              _chosen = option.id;
            }
          });
        }
      });

  Future<void> _analyse() =>
      _busy('Analysing…', (TomCancellationToken cancel) async {
        final ChainAnalysis analysis = await _chain!.analyse(
          _extraction!,
          speakers: _speakers,
          cancel: cancel,
        );
        if (mounted) setState(() => _analysis = analysis);
      });

  /// The chosen transcript, joined with the speakers once they are known.
  MediaTranscript? get _transcript {
    final MediaTranscript? t = _results
        .where((EngineResult r) => r.option.id == _chosen)
        .firstOrNull
        ?.transcript;
    final ChainAnalysis? a = _analysis;
    return t == null || a == null ? t : t.withSpeakers(a.turns);
  }

  Future<void> _export(String name, String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    final String where = await saveExport(name, text);
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Copied; $where')));
  }

  Future<void> _showLicences() async {
    final List<ModelLicence> licences = await _chain!.store.licences();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Models and their licences'),
        content: SingleChildScrollView(
          child: SelectableText(
            licences.isEmpty
                ? 'No model fetched yet.'
                : licences.map((ModelLicence l) => l.toText()).join('\n\n'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  // ---- screen --------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final MediaChain? chain = _chain;
    final Extraction? extraction = _extraction;
    final MediaTranscript? transcript = _transcript;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Tom media'),
        actions: [
          IconButton(
            tooltip: 'Models and their licences',
            icon: const Icon(Icons.gavel),
            onPressed: chain == null ? null : _showLicences,
          ),
        ],
      ),
      body: chain == null
          ? Center(child: Text(_chainError ?? 'Starting the engine…'))
          : ListView(
              key: const Key('chain-page'),
              padding: const EdgeInsets.all(16),
              children: [
                _section('1. Source', _sourceStep()),
                if (_status.isNotEmpty || _cancel != null) _statusLine(),
                if (extraction != null) ...[
                  _section('2. Extraction', _extractionStep(extraction)),
                  _section('3. Transcripts side by side', _transcriptStep()),
                  _section('4. Analysis', _analysisStep()),
                  if (transcript != null)
                    _section('5. Transcript', _exportStep(transcript)),
                ],
              ],
            ),
    );
  }

  Widget _section(String title, Widget body) => Card(
    margin: const EdgeInsets.only(bottom: 16),
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          body,
        ],
      ),
    ),
  );

  Widget _statusLine() => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Row(
      children: [
        if (_cancel != null)
          SizedBox(
            width: 120,
            child: LinearProgressIndicator(value: _progress),
          ),
        const SizedBox(width: 12),
        Expanded(child: Text(_status)),
        if (_cancel != null)
          TextButton(onPressed: _cancel!.cancel, child: const Text('Cancel')),
      ],
    ),
  );

  Widget _sourceStep() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SegmentedButton<_Source>(
        segments: const [
          ButtonSegment(value: _Source.sample, label: Text('Sample video')),
          ButtonSegment(value: _Source.audio, label: Text('Record sound')),
          ButtonSegment(value: _Source.video, label: Text('Record video')),
          ButtonSegment(value: _Source.file, label: Text('A file')),
        ],
        selected: {_sourceKind},
        onSelectionChanged: _cancel != null
            ? null
            : (Set<_Source> s) {
                setState(() => _sourceKind = s.single);
                if (s.single == _Source.file) unawaited(_readInbox());
              },
      ),
      const SizedBox(height: 12),
      switch (_sourceKind) {
        _Source.sample => Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(
            onPressed: _cancel != null ? null : _useSample,
            child: const Text('Use speech_two.mp4 (two voices, 61 s)'),
          ),
        ),
        _Source.audio => AudioRecordPanel(
          onRecorded: (MediaRecording r) => unawaited(_extract(r.source)),
        ),
        _Source.video => VideoRecordPanel(
          onRecorded: (MediaRecording r) => unawaited(_extract(r.source)),
        ),
        _Source.file => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_inbox case final ({String folder, List<String> files}) box)
              ..._inboxList(box),
            _pathField(),
          ],
        ),
      },
    ],
  );

  Future<void> _readInbox() async {
    final ({String folder, List<String> files})? box = await exampleInbox();
    if (mounted) setState(() => _inbox = box);
  }

  /// The files put into the application's own folder, each a button.
  List<Widget> _inboxList(({String folder, List<String> files}) box) => [
    Row(
      children: [
        Expanded(child: SelectableText('Files put into ${box.folder}:')),
        IconButton(
          tooltip: 'Read the folder again',
          icon: const Icon(Icons.refresh),
          onPressed: () => unawaited(_readInbox()),
        ),
      ],
    ),
    Wrap(
      spacing: 8,
      children: [
        if (box.files.isEmpty) const Text('none yet'),
        for (final String path in box.files)
          ActionChip(
            label: Text(path.split(RegExp(r'[/\\]')).last),
            onPressed: _cancel != null
                ? null
                : () => unawaited(_extract(MediaSource.file(path))),
          ),
      ],
    ),
    const SizedBox(height: 8),
  ];

  Widget _pathField() => Row(
    children: [
      Expanded(
        child: TextField(
          key: const Key('source-path'),
          controller: _path,
          decoration: InputDecoration(
            labelText: kIsWeb
                ? 'URL (relative to this page or absolute)'
                : 'Path on this device, or a URL',
          ),
        ),
      ),
      const SizedBox(width: 12),
      FilledButton(
        onPressed: _cancel != null
            ? null
            : () {
                final String text = _path.text.trim();
                if (text.isNotEmpty) {
                  unawaited(_extract(_typedSource(text)));
                }
              },
        child: const Text('Open'),
      ),
    ],
  );

  Widget _extractionStep(Extraction e) {
    final MediaInfo info = e.info;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          [
            '${info.container ?? 'unknown container'}, '
                '${(e.length.inMilliseconds / 1000).toStringAsFixed(2)} s '
                'of sound',
            if (info.hasVideo)
              'video ${info.videoCodec ?? '?'} ${info.width}×${info.height}',
            if (info.hasAudio)
              'sound ${info.audioCodec ?? '?'} ${info.sampleRate} Hz, '
                  '${info.channels} channel(s)',
          ].join(' · '),
        ),
        if (e.frames.isNotEmpty) ...[
          const SizedBox(height: 8),
          SizedBox(
            height: 90,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final MediaFrame f in e.frames)
                  Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: Tooltip(
                      message: '${f.time.inMilliseconds / 1000} s',
                      child: f.format == MediaImageFormat.rgba
                          ? SizedBox(
                              width: 120,
                              child: Center(
                                child: Text('${f.width}×${f.height}'),
                              ),
                            )
                          : Image.memory(f.bytes, height: 90),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _transcriptStep() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          DropdownButton<String>(
            value: _locale,
            items: const [
              DropdownMenuItem(value: 'en-US', child: Text('English')),
              DropdownMenuItem(value: 'de-DE', child: Text('German')),
            ],
            onChanged: _cancel != null
                ? null
                : (String? l) => setState(() => _locale = l ?? _locale),
          ),
          const SizedBox(width: 12),
          FilledButton(
            onPressed: _cancel != null ? null : _transcribeAll,
            child: const Text('Transcribe with every engine'),
          ),
        ],
      ),
      const SizedBox(height: 8),
      for (final EngineOption o in widget.engines)
        if (o.model != null && _ready[o.id] == false)
          ListTile(
            dense: true,
            title: Text(o.title),
            subtitle: _fetching.containsKey(o.id)
                ? LinearProgressIndicator(value: _fetching[o.id])
                : Text(
                    'Not downloaded: '
                    '${(o.model!.downloadSize / 1e6).round()} MB, '
                    '${o.model!.licence}',
                  ),
            trailing: TextButton(
              onPressed: _fetching.containsKey(o.id) ? null : () => _fetch(o),
              child: const Text('Download'),
            ),
          ),
      if (_results.isNotEmpty)
        SizedBox(
          height: 320,
          // Every card built at once: they are few, and side by side is
          // the point.
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [for (final EngineResult r in _results) _resultCard(r)],
            ),
          ),
        ),
    ],
  );

  Widget _resultCard(EngineResult r) {
    final MediaTranscript? t = r.transcript;
    final TranscriberDescription? d = r.description;
    return SizedBox(
      key: Key('result-${r.option.id}'),
      width: 300,
      child: Card.outlined(
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      r.option.title,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  if (t != null)
                    IconButton(
                      tooltip: 'Use this transcript',
                      isSelected: _chosen == r.option.id,
                      icon: const Icon(Icons.radio_button_unchecked),
                      selectedIcon: const Icon(Icons.radio_button_checked),
                      onPressed: () => setState(() => _chosen = r.option.id),
                    ),
                ],
              ),
              if (t != null)
                Text(
                  [
                    '${(r.elapsed.inMilliseconds / 1000).toStringAsFixed(1)} s',
                    '${t.segments.length} segments',
                    t.language ?? '?',
                    if (d != null && d.wordTimes) 'word times',
                    if (d != null && !d.sendsAudio) 'on the device',
                  ].join(' · '),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              const SizedBox(height: 4),
              Expanded(
                child: SingleChildScrollView(
                  child: SelectableText(
                    t?.toText() ?? 'Unavailable: ${r.reason}',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _analysisStep() {
    final ChainAnalysis? a = _analysis;
    String db(double? v, String unit) =>
        v == null ? '–' : '${v.toStringAsFixed(1)} $unit';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Text('Speakers: '),
            DropdownButton<int?>(
              value: _speakers,
              items: [
                const DropdownMenuItem(child: Text('unknown')),
                for (int n = 1; n <= 6; n++)
                  DropdownMenuItem(value: n, child: Text('$n')),
              ],
              onChanged: _cancel != null
                  ? null
                  : (int? n) => setState(() => _speakers = n),
            ),
            const SizedBox(width: 12),
            FilledButton(
              onPressed: _cancel != null ? null : _analyse,
              child: const Text('Analyse'),
            ),
          ],
        ),
        if (a != null) ...[
          const SizedBox(height: 8),
          Text(
            'Loudness ${db(a.signal.loudness.integrated, 'LUFS')} · range '
            '${db(a.signal.loudness.range, 'LU')} · true peak '
            '${db(a.signal.truePeakDbtp, 'dBTP')} · peak '
            '${db(a.signal.peakDbfs, 'dBFS')}',
          ),
          Text(
            '${a.speech.length} stretches of speech · '
            '${{for (final SpeakerTurn t in a.turns) t.speaker}.length} '
            'speaker(s) in ${a.turns.length} turns',
          ),
          Text(
            a.eventsReason ??
                'Sounds: ${a.events.take(5).map((SoundEvent e) => '${e.name} ${(e.probability * 100).round()} %').join(', ')}',
          ),
          if (a.signal.waveform case final Waveform waveform) ...[
            const SizedBox(height: 8),
            MediaWaveformView(
              waveform: waveform,
              speech: a.speech,
              speakers: a.turns,
              position: _position,
              onSeek: (Duration at) => setState(() => _position = at),
            ),
          ],
          if (a.signal.spectrogram case final Spectrogram spectrogram) ...[
            const SizedBox(height: 8),
            MediaSpectrogramView(
              spectrogram: spectrogram,
              position: _position,
              onSeek: (Duration at) => setState(() => _position = at),
            ),
          ],
        ],
      ],
    );
  }

  Widget _exportStep(MediaTranscript transcript) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          Expanded(child: Text(transcript.engine ?? 'transcript')),
          OutlinedButton(
            onPressed: () => _export('transcript.srt', transcript.toSrt()),
            child: const Text('SRT'),
          ),
          const SizedBox(width: 8),
          OutlinedButton(
            onPressed: () => _export('transcript.vtt', transcript.toWebVtt()),
            child: const Text('WebVTT'),
          ),
        ],
      ),
      SizedBox(
        height: 300,
        child: MediaTranscriptView(
          transcript: transcript,
          position: _position,
          onSeek: (Duration at) => setState(() => _position = at),
        ),
      ),
    ],
  );
}
