/// A transcript as a list of segments.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_media_model/tom_media_model.dart';

/// A transcript, one row per segment: its time, its speaker where a speaker
/// analysis named one, and its text. Tapping a row reports the segment's
/// start to [onSeek]; where the segment carries word times, tapping a word
/// reports the word's start. [position] marks the segment being played or
/// shown.
class MediaTranscriptView extends StatelessWidget {
  const MediaTranscriptView({
    super.key,
    required this.transcript,
    this.onSeek,
    this.position,
    this.speakerName,
    this.emptyText = 'No speech found.',
    this.padding = const EdgeInsets.symmetric(vertical: 8),
    this.shrinkWrap = false,
  });

  final MediaTranscript transcript;

  /// Told the time tapped: a segment's start, or a word's.
  final ValueChanged<Duration>? onSeek;

  /// The time being played or shown; its segment is marked.
  final Duration? position;

  /// How a speaker's label is shown; the label as it is by default.
  final String Function(String speaker)? speakerName;

  /// Shown when the transcript has no segment.
  final String emptyText;

  final EdgeInsetsGeometry padding;

  final bool shrinkWrap;

  /// A colour per speaker, the same for a label wherever it appears.
  static Color speakerColor(String speaker, ColorScheme scheme) {
    const List<Color> palette = [
      Color(0xFF1565C0),
      Color(0xFF2E7D32),
      Color(0xFF6A1B9A),
      Color(0xFFAD1457),
      Color(0xFFEF6C00),
      Color(0xFF00838F),
    ];
    int hash = 0;
    for (final int unit in speaker.codeUnits) {
      hash = (hash * 31 + unit) & 0x7fffffff;
    }
    return palette[hash % palette.length];
  }

  /// `m:ss`, or `h:mm:ss` past an hour.
  static String clock(Duration time) {
    final int s = time.inSeconds;
    final String ss = (s % 60).toString().padLeft(2, '0');
    if (s < 3600) return '${s ~/ 60}:$ss';
    final String mm = ((s ~/ 60) % 60).toString().padLeft(2, '0');
    return '${s ~/ 3600}:$mm:$ss';
  }

  @override
  Widget build(BuildContext context) {
    final List<TranscriptSegment> segments = transcript.segments;
    if (segments.isEmpty) {
      return Center(
        child: Padding(padding: padding, child: Text(emptyText)),
      );
    }
    return ListView.builder(
      padding: padding,
      shrinkWrap: shrinkWrap,
      itemCount: segments.length,
      itemBuilder: (BuildContext context, int i) => _SegmentRow(
        segment: segments[i],
        current: _isCurrent(segments[i]),
        onSeek: onSeek,
        speakerName: speakerName,
      ),
    );
  }

  bool _isCurrent(TranscriptSegment s) {
    final Duration? at = position;
    return at != null && at >= s.start && at < s.end;
  }
}

class _SegmentRow extends StatelessWidget {
  const _SegmentRow({
    required this.segment,
    required this.current,
    required this.onSeek,
    required this.speakerName,
  });

  final TranscriptSegment segment;
  final bool current;
  final ValueChanged<Duration>? onSeek;
  final String Function(String speaker)? speakerName;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final String? speaker = segment.speaker;
    final ValueChanged<Duration>? seek = onSeek;
    final Widget text = segment.words.isEmpty || seek == null
        ? Text(segment.text, style: theme.textTheme.bodyLarge)
        : Wrap(
            children: [
              for (final TranscriptWord w in segment.words)
                InkWell(
                  onTap: () => seek(w.start),
                  child: Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: Text(w.text, style: theme.textTheme.bodyLarge),
                  ),
                ),
            ],
          );
    return Material(
      color: current ? scheme.secondaryContainer : Colors.transparent,
      child: InkWell(
        onTap: seek == null ? null : () => seek(segment.start),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 56,
                child: Text(
                  MediaTranscriptView.clock(segment.start),
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (speaker != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: Text(
                          speakerName?.call(speaker) ?? speaker,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: MediaTranscriptView.speakerColor(
                              speaker,
                              scheme,
                            ),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    text,
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
