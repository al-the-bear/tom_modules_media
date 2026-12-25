/// A meter of the sound's level.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_media_model/tom_media_model.dart';

/// A bar that shows how loud the sound is: [level] on a scale of [range]
/// decibels below full scale. Green while the level is comfortable, amber
/// from [warnDbfs], red from [clipDbfs], where the sound is about to
/// distort. With no level (not recording) the bar is empty.
class MediaLevelMeter extends StatelessWidget {
  const MediaLevelMeter({
    super.key,
    required this.level,
    this.range = 60,
    this.warnDbfs = -12,
    this.clipDbfs = -3,
    this.thickness = 12,
    this.axis = Axis.horizontal,
    this.semanticsLabel = 'Sound level',
  });

  /// The level to show; null shows an empty meter.
  final AudioLevel? level;

  /// The decibels the meter spans, below 0 dBFS.
  final double range;

  /// From this level the bar is amber.
  final double warnDbfs;

  /// From this level the bar is red.
  final double clipDbfs;

  /// The bar's height (horizontal) or width (vertical).
  final double thickness;

  final Axis axis;

  /// What a screen reader says before the value.
  final String semanticsLabel;

  /// The colour for [dbfs].
  Color colorFor(double dbfs, ColorScheme scheme) {
    if (dbfs >= clipDbfs) return scheme.error;
    if (dbfs >= warnDbfs) return Colors.amber.shade700;
    return Colors.green.shade600;
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final AudioLevel? current = level;
    final double fill = current?.meter(range: range) ?? 0;
    final Color color = current == null
        ? scheme.outlineVariant
        : colorFor(current.dbfs, scheme);
    final bool horizontal = axis == Axis.horizontal;
    return Semantics(
      label: semanticsLabel,
      value: current == null ? null : '${current.dbfs.round()} dB',
      child: Container(
        width: horizontal ? null : thickness,
        height: horizontal ? thickness : null,
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(thickness / 2),
        ),
        clipBehavior: Clip.antiAlias,
        child: Align(
          alignment: horizontal ? Alignment.centerLeft : Alignment.bottomCenter,
          child: FractionallySizedBox(
            key: const ValueKey('media-level-fill'),
            widthFactor: horizontal ? fill : 1,
            heightFactor: horizontal ? 1 : fill,
            child: ColoredBox(color: color),
          ),
        ),
      ),
    );
  }
}
