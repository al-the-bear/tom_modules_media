/// Where the browser's decoded pieces of sound are placed in a stream: the
/// rule of the WebCodecs reader (`web_plugin.dart`), in plain Dart so it is
/// tested on the VM and in a browser alike.
library;

/// Places the decoded pieces of one stream, in the order they come.
///
/// A piece is placed at its own time (its label, in frames), except that
/// a piece whose label repeats or goes back behind the one before it
/// (laced frames share their block's time) follows on where the last one
/// ended. The first piece of the stream may be put on a packet grid.
///
/// No label is held before the first piece: a number meaning "before
/// every label" would need a value below any frame count, and the obvious
/// one, `-1 << 62`, is 0 in a browser, where a shift is 32-bit.
final class BlockPlacement {
  /// Where the next piece would follow on; null before the first.
  int? _expected;

  /// The label of the piece before; null before the first.
  int? _lastLabel;

  /// Where the piece labelled [label] of [frames] frames goes. [onGrid]
  /// moves the stream's first piece onto its packets' grid, where the
  /// reader knows one (Opus).
  int place(int label, int frames, {int Function(int label)? onGrid}) {
    final int? expected = _expected;
    final int? last = _lastLabel;
    int position = label;
    if (expected == null && onGrid != null) position = onGrid(label);
    if (expected != null && last != null && label <= last) position = expected;
    _lastLabel = label;
    _expected = position + frames;
    return position;
  }

  /// [position] put on the grid of [grid] frames that starts [delay] frames
  /// before the media, when it lies within a millisecond (at [rate]) of it.
  static int onGrid(int position, int grid, int delay, int rate) {
    final int off = (position + delay) % grid;
    final int tolerance = rate ~/ 1000 + 1;
    if (off <= tolerance) return position - off;
    if (grid - off <= tolerance) return position + grid - off;
    return position;
  }
}
