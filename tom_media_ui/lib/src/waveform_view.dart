/// The waveform with speech and speaker marks.
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:tom_media_model/tom_media_model.dart';

import 'transcript_view.dart';

/// A sound's [waveform] (the minimum and maximum of each bucket, as an
/// analyzer gives them), drawn across the widget's width whatever the
/// number of buckets, with optional marks under it: the [speech] stretches
/// as a band, the [speakers]' turns as a band coloured per speaker (the
/// colours of [MediaTranscriptView]); a [position] as a line. A tap or a
/// drag reports the time under it through [onSeek].
///
/// The widget takes the height it is given ([height] when unbounded); the
/// marks take [markHeight] each below the wave.
class MediaWaveformView extends StatelessWidget {
  const MediaWaveformView({
    super.key,
    required this.waveform,
    this.speech = const [],
    this.speakers = const [],
    this.position,
    this.onSeek,
    this.color,
    this.speechColor,
    this.height = 96,
    this.markHeight = 6,
    this.semanticLabel = 'Waveform',
  });

  final Waveform waveform;

  /// Where speech is, drawn as a band below the wave.
  final List<TimeSpan> speech;

  /// Who speaks when, drawn as a band per turn in the speaker's colour.
  final List<SpeakerTurn> speakers;

  /// The time being played or shown, drawn as a line.
  final Duration? position;

  /// Told the time tapped or dragged to.
  final ValueChanged<Duration>? onSeek;

  /// The wave's colour; the theme's primary by default.
  final Color? color;

  /// The speech band's colour; the theme's tertiary by default.
  final Color? speechColor;

  /// The height taken when the parent leaves it open.
  final double height;

  /// The height of each band of marks.
  final double markHeight;

  final String semanticLabel;

  /// The time at [dx] of a widget [width] wide.
  Duration timeAt(double dx, double width) {
    final double f = width <= 0 ? 0 : (dx / width).clamp(0, 1);
    return Duration(
      microseconds: (waveform.duration.inMicroseconds * f).round(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints box) {
        final double width = box.maxWidth.isFinite ? box.maxWidth : 400;
        final double h = box.maxHeight.isFinite ? box.maxHeight : height;
        void seek(Offset at) => onSeek?.call(timeAt(at.dx, width));
        final Widget paint = CustomPaint(
          size: Size(width, h),
          painter: _WaveformPainter(
            waveform: waveform,
            speech: speech,
            speakers: speakers,
            position: position,
            wave: color ?? scheme.primary,
            speechColor: speechColor ?? scheme.tertiary,
            axis: scheme.outlineVariant,
            marker: scheme.error,
            markHeight: markHeight,
            speakerColor: (String s) =>
                MediaTranscriptView.speakerColor(s, scheme),
          ),
        );
        return Semantics(
          container: true,
          label: semanticLabel,
          value: position == null
              ? null
              : '${position!.inSeconds} of ${waveform.duration.inSeconds} s',
          child: onSeek == null
              ? paint
              : GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (TapDownDetails d) => seek(d.localPosition),
                  onHorizontalDragUpdate: (DragUpdateDetails d) =>
                      seek(d.localPosition),
                  child: paint,
                ),
        );
      },
    );
  }
}

class _WaveformPainter extends CustomPainter {
  _WaveformPainter({
    required this.waveform,
    required this.speech,
    required this.speakers,
    required this.position,
    required this.wave,
    required this.speechColor,
    required this.axis,
    required this.marker,
    required this.markHeight,
    required this.speakerColor,
  });

  final Waveform waveform;
  final List<TimeSpan> speech;
  final List<SpeakerTurn> speakers;
  final Duration? position;
  final Color wave;
  final Color speechColor;
  final Color axis;
  final Color marker;
  final double markHeight;
  final Color Function(String speaker) speakerColor;

  @override
  void paint(Canvas canvas, Size size) {
    final int bands = (speech.isEmpty ? 0 : 1) + (speakers.isEmpty ? 0 : 1);
    final double waveHeight = math.max(0, size.height - bands * markHeight);
    final double mid = waveHeight / 2;
    canvas.drawLine(
      Offset(0, mid),
      Offset(size.width, mid),
      Paint()..color = axis,
    );
    final int n = waveform.length;
    if (n > 0 && size.width > 0) {
      // One vertical line per pixel column, over the buckets it covers.
      final Paint line = Paint()
        ..color = wave
        ..strokeWidth = 1;
      final int columns = size.width.floor();
      for (int x = 0; x < columns; x++) {
        final int from = x * n ~/ columns;
        final int to = math.max(from + 1, (x + 1) * n ~/ columns);
        double low = 0;
        double high = 0;
        for (int i = from; i < to && i < n; i++) {
          low = math.min(low, waveform.min[i]);
          high = math.max(high, waveform.max[i]);
        }
        canvas.drawLine(
          Offset(x + 0.5, mid - high.clamp(-1, 1) * mid),
          Offset(x + 0.5, mid - low.clamp(-1, 1) * mid + 0.5),
          line,
        );
      }
    }
    double top = waveHeight;
    final double total = waveform.duration.inMicroseconds.toDouble();
    double xOf(Duration t) =>
        total <= 0 ? 0 : t.inMicroseconds / total * size.width;
    if (speech.isNotEmpty) {
      final Paint paint = Paint()..color = speechColor;
      for (final TimeSpan s in speech) {
        canvas.drawRect(
          Rect.fromLTRB(xOf(s.start), top + 1, xOf(s.end), top + markHeight),
          paint,
        );
      }
      top += markHeight;
    }
    if (speakers.isNotEmpty) {
      for (final SpeakerTurn t in speakers) {
        canvas.drawRect(
          Rect.fromLTRB(
            xOf(t.span.start),
            top + 1,
            xOf(t.span.end),
            top + markHeight,
          ),
          Paint()..color = speakerColor(t.speaker),
        );
      }
    }
    final Duration? at = position;
    if (at != null) {
      final double x = xOf(at);
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, size.height),
        Paint()
          ..color = marker
          ..strokeWidth = 2,
      );
    }
  }

  @override
  bool shouldRepaint(_WaveformPainter old) =>
      old.waveform != waveform ||
      old.speech != speech ||
      old.speakers != speakers ||
      old.position != position ||
      old.wave != wave ||
      old.speechColor != speechColor;
}
