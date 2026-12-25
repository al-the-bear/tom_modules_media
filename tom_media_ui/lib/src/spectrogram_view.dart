/// The spectrogram.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:tom_media_model/tom_media_model.dart';

/// A sound's [spectrogram] (columns over time, bands of frequency in dB, as
/// an analyzer gives them): time from left to right across the widget's
/// width whatever the number of columns, frequency from the lowest band at
/// the bottom to the highest at the top, each level between [minDb] and
/// [maxDb] coloured on a dark-to-bright scale ([colorFor]). A [position] is
/// drawn as a line; a tap reports the time under it through [onSeek].
class MediaSpectrogramView extends StatelessWidget {
  const MediaSpectrogramView({
    super.key,
    required this.spectrogram,
    this.minDb = -100,
    this.maxDb = -20,
    this.position,
    this.onSeek,
    this.height = 128,
    this.semanticLabel = 'Spectrogram',
  }) : assert(maxDb > minDb);

  final Spectrogram spectrogram;

  /// The level drawn darkest; anything below is too.
  final double minDb;

  /// The level drawn brightest; anything above is too.
  final double maxDb;

  final Duration? position;
  final ValueChanged<Duration>? onSeek;

  /// The height taken when the parent leaves it open.
  final double height;

  final String semanticLabel;

  /// The colour of a [level] between [minDb] and [maxDb]: black, violet,
  /// red, orange, pale yellow, which reads as louder in grey as well.
  static Color colorFor(double level, double minDb, double maxDb) {
    const List<Color> stops = [
      Color(0xFF000004),
      Color(0xFF420A68),
      Color(0xFFB12A5A),
      Color(0xFFF07F12),
      Color(0xFFFCFFA4),
    ];
    final double f = ((level - minDb) / (maxDb - minDb)).clamp(0, 1);
    final double at = f * (stops.length - 1);
    final int i = math.min(at.floor(), stops.length - 2);
    return Color.lerp(stops[i], stops[i + 1], at - i)!;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (BuildContext context, BoxConstraints box) {
      final double width = box.maxWidth.isFinite ? box.maxWidth : 400;
      final double h = box.maxHeight.isFinite ? box.maxHeight : height;
      final Widget paint = CustomPaint(
        size: Size(width, h),
        painter: _SpectrogramPainter(
          spectrogram,
          minDb,
          maxDb,
          position,
          Theme.of(context).colorScheme.surface,
        ),
      );
      return Semantics(
        container: true,
        label: semanticLabel,
        value:
            '${spectrogram.minHz.round()} to ${spectrogram.maxHz.round()} Hz '
            'over ${spectrogram.duration.inSeconds} s',
        child: onSeek == null
            ? paint
            : GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (TapDownDetails d) {
                  final double f = width <= 0
                      ? 0
                      : (d.localPosition.dx / width).clamp(0, 1);
                  onSeek!(
                    Duration(
                      microseconds: (spectrogram.duration.inMicroseconds * f)
                          .round(),
                    ),
                  );
                },
                child: paint,
              ),
      );
    },
  );
}

class _SpectrogramPainter extends CustomPainter {
  _SpectrogramPainter(
    this.spectrogram,
    this.minDb,
    this.maxDb,
    this.position,
    this.marker,
  );

  final Spectrogram spectrogram;
  final double minDb;
  final double maxDb;
  final Duration? position;
  final Color marker;

  @override
  void paint(Canvas canvas, Size size) {
    final List<Float32List> columns = spectrogram.columns;
    final int bands = spectrogram.bands;
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = MediaSpectrogramView.colorFor(minDb, minDb, maxDb),
    );
    if (columns.isEmpty || size.width <= 0) return;
    // At most one cell per pixel column: more columns than pixels are
    // averaged.
    final int across = math.min(columns.length, size.width.floor());
    final double cellWidth = size.width / across;
    final double cellHeight = size.height / bands;
    final Paint cell = Paint();
    for (int x = 0; x < across; x++) {
      final int from = x * columns.length ~/ across;
      final int to = math.max(from + 1, (x + 1) * columns.length ~/ across);
      for (int b = 0; b < bands; b++) {
        double sum = 0;
        for (int c = from; c < to; c++) {
          sum += columns[c][b];
        }
        cell.color = MediaSpectrogramView.colorFor(
          sum / (to - from),
          minDb,
          maxDb,
        );
        canvas.drawRect(
          Rect.fromLTWH(
            x * cellWidth,
            size.height - (b + 1) * cellHeight,
            cellWidth + 0.5,
            cellHeight + 0.5,
          ),
          cell,
        );
      }
    }
    final Duration? at = position;
    final int total = spectrogram.duration.inMicroseconds;
    if (at != null && total > 0) {
      final double x = at.inMicroseconds / total * size.width;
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
  bool shouldRepaint(_SpectrogramPainter old) =>
      old.spectrogram != spectrogram ||
      old.minDb != minDb ||
      old.maxDb != maxDb ||
      old.position != position;
}
