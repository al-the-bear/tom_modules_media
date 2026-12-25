/// The chain on one screen, top to bottom: a source, its extraction, its
/// transcripts side by side, its analysis, the chosen transcript exported.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:tom_media_capture/tom_media_capture.dart';

import '../camera/camera_recorder_panel.dart';
import '../camera/opened_video_camera.dart';
import '../record/audio_recorder_panel.dart';
import '../storage.dart';
import 'chain.dart';
import 'platform.dart';
import 'views.dart';

enum _Source { sample, audio, video, file, storage }

/// The whole chain on one screen, over the implementations [platform]
/// gives: the processors are started when the screen is shown and stopped
/// when it goes.
class ChainScreen extends StatefulWidget {
  const ChainScreen({
    required this.platform,
    this.engineFilter,
    this.storage,
    super.key,
  });

  final ChainPlatform platform;

  /// Where a file is opened from and the results are saved to (a GitHub
  /// repository, a folder); none where the host offers none.
  final DemoStorage? storage;

  /// Which of the host's engines are offered; every one when null. A test
  /// leaves out an engine that would ask for a permission nobody answers.
  final bool Function(ChainEngine engine)? engineFilter;

  @override
  State<ChainScreen> createState() => _ChainScreenState();
}

class _ChainScreenState extends State<ChainScreen> {
  MediaChain? _chain;
  String? _chainError;
  _Source _sourceKind = _Source.sample;
  final TextEditingController _path = TextEditingController();
  ChainInbox? _inbox;

  /// The media files in [ChainScreen.storage], once listed.
  List<String>? _stored;
  String? _storedError;

  /// The last recording made here, which can be saved.
  MediaRecording? _recording;

  /// The microphone's recorder while *Record sound* is chosen, made by the
  /// platform and disposed here.
  Future<MediaAudioRecorder>? _microphone;

  /// The camera while *Record video* is chosen, made by the platform; its
  /// recorder is disposed here.
  ChainCamera? _camera;

  /// What the results are named after: the source's file name.
  String _sourceName = 'sample';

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

  List<ChainEngine> get _engines {
    final List<ChainEngine> all = _chain?.engines ?? const [];
    final bool Function(ChainEngine)? keep = widget.engineFilter;
    return keep == null ? all : all.where(keep).toList();
  }

  @override
  void initState() {
    super.initState();
    unawaited(_open());
  }

  Future<void> _open() async {
    try {
      final MediaChain chain = MediaChain(await widget.platform.start());
      if (!mounted) {
        await chain.dispose();
        return;
      }
      setState(() => _chain = chain);
      await _refreshReady();
    } on MediaException catch (e) {
      if (mounted) setState(() => _chainError = _said(e));
    }
  }

  Future<void> _refreshReady() async {
    for (final ChainEngine e in _engines) {
      final bool ready = await _chain!.isReady(e);
      if (mounted) setState(() => _ready[e.id] = ready);
    }
  }

  /// The recorder of [_microphone], made the first time it is shown.
  Future<MediaAudioRecorder> get _audioRecorder =>
      _microphone ??= widget.platform.createAudioRecorder();

  /// [_camera], made the first time it is shown.
  ChainCamera get _videoCamera => _camera ??= widget.platform.createCamera();

  /// Disposes the recorders [keep] does not show. After the frame: the
  /// panel that used one closes what it opened when it leaves the tree.
  void _releaseRecorders([_Source? keep]) {
    final Future<MediaAudioRecorder>? microphone = _microphone;
    if (keep != _Source.audio && microphone != null) {
      _microphone = null;
      _afterFrame(() async => (await microphone).dispose());
    }
    final ChainCamera? camera = _camera;
    if (keep != _Source.video && camera != null) {
      _camera = null;
      _afterFrame(camera.recorder.dispose);
    }
  }

  /// The chain's camera as the camera panel opens one.
  Future<OpenedVideoCamera> _openCamera(
    VideoRecordingSettings settings, {
    MediaProgressCallback? onProgress,
  }) => _videoCamera.open(settings.camera);

  static void _afterFrame(Future<void> Function() action) =>
      WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(action()));

  @override
  void dispose() {
    _releaseRecorders();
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
        setState(() => _status = _said(e));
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
    _sourceName = 'speech_two';
    await _extract(await loadChainSample());
  }

  /// The last segment of [path] without its extension.
  static String _baseName(String path) {
    final String last = path.split(RegExp(r'[/\\]')).last;
    final int dot = last.lastIndexOf('.');
    return dot > 0 ? last.substring(0, dot) : last;
  }

  /// The name a saved result gets: the source's name and [what].
  String _resultName(String what) => '${_sourceName}_$what';

  Future<void> _readStorage() async {
    setState(() {
      _stored = null;
      _storedError = null;
    });
    try {
      final List<String> files = await widget.storage!.listMedia();
      if (mounted) setState(() => _stored = files);
    } on Object catch (e) {
      if (mounted) setState(() => _storedError = '$e');
    }
  }

  Future<void> _openStored(String path) async {
    _sourceName = _baseName(path);
    MediaSource source;
    try {
      setState(() => _status = 'Fetching $path…');
      source = await widget.storage!.open(path);
    } on Object catch (e) {
      if (mounted) setState(() => _status = 'Could not open $path: $e');
      return;
    }
    await _extract(source);
  }

  /// Saves through [save] and says where it went, or why it did not.
  Future<void> _saveTo(String what, Future<String> Function() save) async {
    String message;
    try {
      message = 'Saved $what: ${await save()}';
    } on Object catch (e) {
      message = 'Could not save $what: $e';
    }
    if (!mounted) return;
    setState(() => _status = message);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _saveRecording() {
    final MediaRecording r = _recording!;
    final String ext = switch (r.source) {
      MediaFileSource(:final String path) => path.split('.').last,
      _ => 'bin',
    };
    return _saveTo(
      'the recording',
      () => widget.storage!.saveSource('$_sourceName.$ext', r.source),
    );
  }

  Future<void> _saveTranscript(MediaTranscript t) =>
      _saveTo('the transcript', () async {
        final DemoStorage s = widget.storage!;
        final List<String> where = [
          for (final (String ext, String text) in [
            ('txt', t.toText()),
            ('srt', t.toSrt()),
            ('vtt', t.toWebVtt()),
          ])
            await s.save(
              _resultName('transcript.$ext'),
              Uint8List.fromList(utf8.encode(text)),
            ),
        ];
        return where.join(', ');
      });

  Future<void> _saveAnalysis(ChainAnalysis a) => _saveTo(
    'the analysis',
    () => widget.storage!.save(
      _resultName('analysis.json'),
      Uint8List.fromList(
        utf8.encode(const JsonEncoder.withIndent('  ').convert(a.toJson())),
      ),
    ),
  );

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

  Future<void> _fetch(ChainEngine engine) async {
    setState(() => _fetching[engine.id] = 0);
    try {
      await engine.model!.fetch(
        onProgress: (double? fraction) {
          if (mounted) setState(() => _fetching[engine.id] = fraction);
        },
      );
    } on MediaException catch (e) {
      if (mounted) setState(() => _status = _said(e));
    }
    if (mounted) setState(() => _fetching.remove(engine.id));
    await _refreshReady();
  }

  Future<void> _transcribeAll() =>
      _busy('Transcribing…', (TomCancellationToken cancel) async {
        setState(() {
          _results.clear();
          _chosen = null;
        });
        for (final ChainEngine engine in _engines) {
          setState(() => _status = 'Transcribing with ${engine.title}…');
          final EngineResult result = await _chain!.transcribe(
            engine,
            _extraction!,
            locale: _locale,
            onProgress: _onProgress,
            cancel: cancel,
          );
          if (!mounted) return;
          setState(() {
            _results.add(result);
            if (_chosen == null && result.transcript != null) {
              _chosen = engine.id;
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
        .where((EngineResult r) => r.engine.id == _chosen)
        .firstOrNull
        ?.transcript;
    final ChainAnalysis? a = _analysis;
    return t == null || a == null ? t : t.withSpeakers(a.turns);
  }

  Future<void> _export(String name, String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    final String where = await widget.platform.saveExport(name, text);
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Copied; $where')));
  }

  Future<void> _showLicences() async {
    final List<ChainLicence> licences = await _chain!.licences();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Models and their licences'),
        content: SingleChildScrollView(
          child: SelectableText(
            licences.isEmpty
                ? 'No model fetched yet.'
                : licences.map((ChainLicence l) => l.text).join('\n\n'),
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

  void _seek(Duration at) => setState(() => _position = at);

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
                  _section(
                    '2. Extraction',
                    ExtractionView(extraction: extraction),
                  ),
                  _section('3. Transcripts side by side', _transcriptStep()),
                  _section('4. Analysis', _analysisStep()),
                  if (transcript != null)
                    _section(
                      '5. Transcript',
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TranscriptExportView(
                            transcript: transcript,
                            onExport: (String name, String text) =>
                                unawaited(_export(name, text)),
                            position: _position,
                            onSeek: _seek,
                          ),
                          if (widget.storage != null)
                            Align(
                              alignment: Alignment.centerLeft,
                              child: OutlinedButton.icon(
                                key: const Key('save-transcript'),
                                icon: const Icon(Icons.cloud_upload_outlined),
                                onPressed: _cancel != null
                                    ? null
                                    : () => unawaited(
                                        _saveTranscript(transcript),
                                      ),
                                label: const Text(
                                  'Save text, SRT and WebVTT to storage',
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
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
      // Five choices are wider than a phone: the row scrolls.
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SegmentedButton<_Source>(
          segments: [
            const ButtonSegment(
              value: _Source.sample,
              label: Text('Sample video'),
            ),
            const ButtonSegment(
              value: _Source.audio,
              label: Text('Record sound'),
            ),
            const ButtonSegment(
              value: _Source.video,
              label: Text('Record video'),
            ),
            const ButtonSegment(value: _Source.file, label: Text('A file')),
            if (widget.storage != null)
              const ButtonSegment(
                value: _Source.storage,
                label: Text('From storage'),
              ),
          ],
          selected: {_sourceKind},
          onSelectionChanged: _cancel != null
              ? null
              : (Set<_Source> s) {
                  setState(() => _sourceKind = s.single);
                  _releaseRecorders(s.single);
                  if (s.single == _Source.file) unawaited(_readInbox());
                  if (s.single == _Source.storage) unawaited(_readStorage());
                },
        ),
      ),
      const SizedBox(height: 12),
      switch (_sourceKind) {
        _Source.sample => Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(
            onPressed: _cancel != null ? null : _useSample,
            child: const Text('Use speech_two.mp4 (six readers, 61 s)'),
          ),
        ),
        _Source.audio => FutureBuilder<MediaAudioRecorder>(
          future: _audioRecorder,
          builder:
              (BuildContext context, AsyncSnapshot<MediaAudioRecorder> s) =>
                  switch (s) {
                    AsyncSnapshot(:final MediaAudioRecorder data) =>
                      AudioRecorderPanel(
                        recorder: data,
                        scrollable: false,
                        onRecorded: _recorded,
                      ),
                    AsyncSnapshot(:final Object error) => Text(
                      'No microphone recorder: $error',
                    ),
                    _ => const LinearProgressIndicator(),
                  },
        ),
        _Source.video => CameraRecorderPanel(
          recorder: _videoCamera.recorder,
          open: _openCamera,
          previewHeight: 240,
          scrollable: false,
          onRecorded: _recorded,
        ),
        _Source.file => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_inbox case final ChainInbox box) ..._inboxList(box),
            _pathField(),
          ],
        ),
        _Source.storage => _storageList(),
      },
      if (widget.storage != null &&
          _recording != null &&
          (_sourceKind == _Source.audio || _sourceKind == _Source.video))
        Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: OutlinedButton.icon(
              key: const Key('save-recording'),
              icon: const Icon(Icons.cloud_upload_outlined),
              onPressed: _cancel != null ? null : _saveRecording,
              label: const Text('Save the recording'),
            ),
          ),
        ),
    ],
  );

  void _recorded(MediaRecording r) {
    final String name = switch (r.source) {
      MediaFileSource(:final String path) => _baseName(path),
      _ => 'recording',
    };
    setState(() {
      _recording = r;
      _sourceName = name;
    });
    unawaited(_extract(r.source));
  }

  /// The media files in the storage, each a button.
  Widget _storageList() {
    final List<String>? files = _stored;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: SelectableText('Media in ${widget.storage!.description}:'),
            ),
            IconButton(
              tooltip: 'List again',
              icon: const Icon(Icons.refresh),
              onPressed: () => unawaited(_readStorage()),
            ),
          ],
        ),
        if (_storedError case final String e)
          Text('Could not list: $e')
        else if (files == null)
          const LinearProgressIndicator()
        else
          Wrap(
            spacing: 8,
            children: [
              if (files.isEmpty) const Text('none yet'),
              for (final String path in files)
                ActionChip(
                  key: Key('stored-$path'),
                  label: Text(path),
                  onPressed: _cancel != null
                      ? null
                      : () => unawaited(_openStored(path)),
                ),
            ],
          ),
      ],
    );
  }

  Future<void> _readInbox() async {
    final ChainInbox? box = await widget.platform.inbox();
    if (mounted) setState(() => _inbox = box);
  }

  /// The files put into the application's own folder, each a button.
  List<Widget> _inboxList(ChainInbox box) => [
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
                : () {
                    _sourceName = _baseName(path);
                    unawaited(_extract(MediaSource.file(path)));
                  },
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
                  _sourceName = _baseName(text);
                  unawaited(_extract(_typedSource(text)));
                }
              },
        child: const Text('Open'),
      ),
    ],
  );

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
      for (final ChainEngine e in _engines)
        if (e.model case final ChainModel model when _ready[e.id] == false)
          ListTile(
            dense: true,
            title: Text(e.title),
            subtitle: _fetching.containsKey(e.id)
                ? LinearProgressIndicator(value: _fetching[e.id])
                : Text(
                    'Not downloaded: '
                    '${(model.downloadSize / 1e6).round()} MB, '
                    '${model.licence}',
                  ),
            trailing: TextButton(
              onPressed: _fetching.containsKey(e.id) ? null : () => _fetch(e),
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
              children: [
                for (final EngineResult r in _results)
                  EngineResultCard(
                    result: r,
                    chosen: _chosen == r.engine.id,
                    onChoose: () => setState(() => _chosen = r.engine.id),
                  ),
              ],
            ),
          ),
        ),
    ],
  );

  Widget _analysisStep() {
    final ChainAnalysis? a = _analysis;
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
          ChainAnalysisView(analysis: a, position: _position, onSeek: _seek),
          if (widget.storage != null)
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                key: const Key('save-analysis'),
                icon: const Icon(Icons.cloud_upload_outlined),
                onPressed: _cancel != null
                    ? null
                    : () => unawaited(_saveAnalysis(a)),
                label: const Text('Save the analysis as JSON'),
              ),
            ),
        ],
      ],
    );
  }
}

/// [e] in words for the status line: the message, then the platform's own
/// reason where it gave one, so the user can see why.
String _said(MediaException e) => [e.message, ?e.detail].join(' ');
