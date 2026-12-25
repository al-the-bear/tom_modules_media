/// The chain's results as widgets, each showing one step's result and
/// holding no state of its own: the screen composes them, and another
/// screen can show a single step the same way.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_media_analysis/tom_media_analysis.dart';
import 'package:tom_media_transcribe/tom_media_transcribe.dart'
    show TranscriberDescription;
import 'package:tom_media_ui/tom_media_ui.dart';

import '../analysis/music.dart';
import 'chain.dart';

/// An extraction's facts in one line and, for a video, its frame strip.
class ExtractionView extends StatelessWidget {
  const ExtractionView({super.key, required this.extraction});

  final Extraction extraction;

  @override
  Widget build(BuildContext context) {
    final MediaInfo info = extraction.info;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          [
            '${info.container ?? 'unknown container'}, '
                '${(extraction.length.inMilliseconds / 1000).toStringAsFixed(2)} s '
                'of sound',
            if (info.hasVideo)
              'video ${info.videoCodec ?? '?'} ${info.width}×${info.height}',
            if (info.hasAudio)
              'sound ${info.audioCodec ?? '?'} ${info.sampleRate} Hz, '
                  '${info.channels} channel(s)',
          ].join(' · '),
        ),
        if (extraction.frames.isNotEmpty) ...[
          const SizedBox(height: 8),
          FrameStrip(frames: extraction.frames),
        ],
      ],
    );
  }
}

/// Frames side by side, each with its time; a frame given as raw pixels is
/// shown by its size.
class FrameStrip extends StatelessWidget {
  const FrameStrip({super.key, required this.frames, this.height = 90});

  final List<MediaFrame> frames;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: ListView(
      scrollDirection: Axis.horizontal,
      children: [
        for (final MediaFrame f in frames)
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Tooltip(
              message: '${f.time.inMilliseconds / 1000} s',
              child: f.format == MediaImageFormat.rgba
                  ? SizedBox(
                      width: height * 4 / 3,
                      child: Center(child: Text('${f.width}×${f.height}')),
                    )
                  : Image.memory(f.bytes, height: height),
            ),
          ),
      ],
    ),
  );
}

/// One engine's answer as a card: its name, the time it took and what it
/// offers, and the transcript or why there is none. With [onChoose] a
/// transcript can be picked as the one to use.
class EngineResultCard extends StatelessWidget {
  EngineResultCard({
    required this.result,
    this.chosen = false,
    this.onChoose,
    this.width = 300,
  }) : super(key: Key('result-${result.engine.id}'));

  final EngineResult result;

  /// Whether this is the transcript in use.
  final bool chosen;
  final VoidCallback? onChoose;
  final double width;

  @override
  Widget build(BuildContext context) {
    final MediaTranscript? t = result.transcript;
    final TranscriberDescription? d = result.description;
    return SizedBox(
      width: width,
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
                      result.engine.title,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  if (t != null && onChoose != null)
                    IconButton(
                      tooltip: 'Use this transcript',
                      isSelected: chosen,
                      icon: const Icon(Icons.radio_button_unchecked),
                      selectedIcon: const Icon(Icons.radio_button_checked),
                      onPressed: onChoose,
                    ),
                ],
              ),
              if (t != null)
                Text(
                  [
                    '${(result.elapsed.inMilliseconds / 1000).toStringAsFixed(1)} s',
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
                    t?.toText() ?? 'Unavailable: ${result.reason}',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// An analysis: loudness, tempo and key, speech and speakers, sound
/// events, and the waveform and spectrogram, a tap on either telling
/// [onSeek].
class ChainAnalysisView extends StatelessWidget {
  const ChainAnalysisView({
    super.key,
    required this.analysis,
    this.position,
    this.onSeek,
  });

  final ChainAnalysis analysis;

  /// The position marked in the views.
  final Duration? position;
  final ValueChanged<Duration>? onSeek;

  @override
  Widget build(BuildContext context) {
    final ChainAnalysis a = analysis;
    String db(double? v, String unit) =>
        v == null ? '–' : '${v.toStringAsFixed(1)} $unit';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Loudness ${db(a.signal.loudness.integrated, 'LUFS')} · range '
          '${db(a.signal.loudness.range, 'LU')} · true peak '
          '${db(a.signal.truePeakDbtp, 'dBTP')} · peak '
          '${db(a.signal.peakDbfs, 'dBFS')}',
        ),
        MusicFiguresView(music: a.music),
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
            position: position,
            onSeek: onSeek,
          ),
        ],
        if (a.signal.spectrogram case final Spectrogram spectrogram) ...[
          const SizedBox(height: 8),
          MediaSpectrogramView(
            spectrogram: spectrogram,
            position: position,
            onSeek: onSeek,
          ),
        ],
      ],
    );
  }
}

/// A transcript with its export buttons: SRT and WebVTT, each handed to
/// [onExport] with a file name.
class TranscriptExportView extends StatelessWidget {
  const TranscriptExportView({
    super.key,
    required this.transcript,
    required this.onExport,
    this.position,
    this.onSeek,
  });

  final MediaTranscript transcript;

  /// Told the file name and the text of an export the user asked for.
  final void Function(String name, String text) onExport;
  final Duration? position;
  final ValueChanged<Duration>? onSeek;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          Expanded(child: Text(transcript.engine ?? 'transcript')),
          OutlinedButton(
            onPressed: () => onExport('transcript.srt', transcript.toSrt()),
            child: const Text('SRT'),
          ),
          const SizedBox(width: 8),
          OutlinedButton(
            onPressed: () => onExport('transcript.vtt', transcript.toWebVtt()),
            child: const Text('WebVTT'),
          ),
        ],
      ),
      SizedBox(
        height: 300,
        child: MediaTranscriptView(
          transcript: transcript,
          position: position,
          onSeek: onSeek,
        ),
      ),
    ],
  );
}
