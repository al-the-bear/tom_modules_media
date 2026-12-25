import 'package:material_ui/material_ui.dart';
import 'package:tom_media_transcribe/tom_media_transcribe.dart';
import 'package:tom_media_ui/tom_media_ui.dart';

import 'fixture_transcription.dart';
import 'named_transcriber.dart';
import 'speech_fixture.dart';

/// Transcribes a speech fixture with a transcriber the user picks and shows
/// the transcript with its word error rate and the time it took.
///
/// The body of a screen, without a scaffold: a host puts it under its own
/// app bar (with, say, the models' licences). Each transcription opens the
/// chosen transcriber (with the fixture's language, so a recognizer made
/// for one language gets the right one), shows how opening goes — a model
/// download with its fraction — and disposes it after; Cancel stops both.
class FixtureTranscriptionPanel extends StatefulWidget {
  const FixtureTranscriptionPanel({
    super.key,
    required this.transcribers,
    this.fixtures = SpeechFixture.all,
  }) : assert(transcribers.length > 0, 'at least one transcriber');

  /// The transcribers to choose from; the choice is hidden when there is
  /// only one.
  final List<NamedTranscriber> transcribers;

  /// The fixtures to choose from.
  final List<SpeechFixture> fixtures;

  @override
  State<FixtureTranscriptionPanel> createState() =>
      _FixtureTranscriptionPanelState();
}

class _FixtureTranscriptionPanelState extends State<FixtureTranscriptionPanel> {
  late NamedTranscriber _transcriber = widget.transcribers.first;
  late SpeechFixture _fixture = widget.fixtures.first;
  String _status = '';
  double? _progress;
  Duration? _tapped;
  FixtureTranscription? _done;
  TomCancellationSource? _cancel;

  void _set(void Function() change) {
    if (mounted) setState(change);
  }

  Future<void> _transcribe() async {
    final TomCancellationSource cancel = TomCancellationSource();
    final NamedTranscriber named = _transcriber;
    final SpeechFixture fixture = _fixture;
    _set(() {
      _cancel = cancel;
      _done = null;
      _tapped = null;
      _progress = null;
      _status = 'opening ${named.name}';
    });
    MediaTranscriber? transcriber;
    try {
      transcriber = await named.open(
        TranscriberSetup(
          language: fixture.language,
          cancel: cancel.token,
          onProgress: (String note, double? fraction) => _set(() {
            _status = note;
            _progress = fraction;
          }),
        ),
      );
      final MediaCapability can = await transcriber.capabilities(
        cancel: cancel.token,
      );
      if (!can.available) {
        throw MediaUnavailable(can.reason ?? 'unavailable');
      }
      _set(() {
        _status = 'transcribing $fixture';
        _progress = null;
      });
      final FixtureTranscription done = await transcribeFixture(
        transcriber,
        fixture,
        cancel: cancel.token,
        onProgress: (MediaProgress p) =>
            _set(() => _status = 'transcribing: ${p.done.inSeconds} s'),
      );
      _set(() {
        _done = done;
        _status = describeTranscription(done);
      });
    } on TomOperationCancelled {
      _set(() => _status = 'cancelled');
    } on MediaException catch (e) {
      _set(() => _status = [e.message, ?e.detail].join(' '));
    } finally {
      await transcriber?.dispose();
      _set(() {
        _cancel = null;
        _progress = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool busy = _cancel != null;
    final FixtureTranscription? done = _done;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Wrap(
            spacing: 16,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (widget.transcribers.length > 1)
                DropdownButton<NamedTranscriber>(
                  value: _transcriber,
                  items: [
                    for (final NamedTranscriber t in widget.transcribers)
                      DropdownMenuItem(value: t, child: Text(t.name)),
                  ],
                  onChanged: busy
                      ? null
                      : (NamedTranscriber? t) =>
                            setState(() => _transcriber = t!),
                ),
              DropdownButton<SpeechFixture>(
                value: _fixture,
                items: [
                  for (final SpeechFixture f in widget.fixtures)
                    DropdownMenuItem(value: f, child: Text(f.name)),
                ],
                onChanged: busy
                    ? null
                    : (SpeechFixture? f) => setState(() => _fixture = f!),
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
          child: done == null
              ? const SizedBox.shrink()
              : MediaTranscriptView(
                  transcript: done.transcript,
                  onSeek: (Duration at) => setState(() => _tapped = at),
                ),
        ),
      ],
    );
  }
}

/// One line about a transcription: the engine, the language it reported,
/// the time taken and the word error rate.
String describeTranscription(FixtureTranscription done) => [
  done.transcript.engine,
  done.transcript.language ?? 'language not reported',
  '${done.elapsed.inMilliseconds} ms',
  'word error rate ${(done.wordErrorRate * 100).toStringAsFixed(1)} %',
].join(', ');
