// Where the browser's decoded pieces of sound are placed. Pure Dart, so it
// runs on the VM and in a browser alike, where a shift is 32-bit and a
// sentinel of `-1 << 62` would be 0:
//
//   flutter test test/block_placement_test.dart
//   flutter test --platform chrome test/block_placement_test.dart

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_media_extract_platform/src/web/block_placement.dart';

void main() {
  test('the first piece of a stream is placed at its own time', () {
    expect(BlockPlacement().place(0, 1024), 0);
    expect(BlockPlacement().place(48000, 1024), 48000);
    // A negative label (a codec's priming before the media) stays its own:
    // nothing before the first piece makes it follow on.
    expect(BlockPlacement().place(-312, 960), -312);
  });

  test('later pieces at their own time; a repeated or earlier label '
      'follows on where the last piece ended', () {
    final BlockPlacement p = BlockPlacement();
    expect(p.place(0, 1024), 0);
    expect(p.place(1024, 1024), 1024);
    // Laced frames share their block's time: they follow on.
    expect(p.place(1024, 1024), 2048);
    expect(p.place(1000, 512), 3072);
    // A label ahead again is taken as it is (a gap in the stream).
    expect(p.place(9000, 1024), 9000);
  });

  test('the first piece goes onto the grid, the later ones do not', () {
    final BlockPlacement p = BlockPlacement();
    int onGrid(int l) => BlockPlacement.onGrid(l, 960, 312, 48000);
    // 1 ms off the 20 ms grid that starts 312 frames before the media.
    expect(p.place(649, 960, onGrid: onGrid), 648);
    expect(p.place(1650, 960, onGrid: onGrid), 1650);
  });

  test('onGrid moves a position within a millisecond of the grid only', () {
    expect(BlockPlacement.onGrid(1000, 960, 0, 48000), 960);
    expect(BlockPlacement.onGrid(1919, 960, 0, 48000), 1920);
    expect(BlockPlacement.onGrid(1400, 960, 0, 48000), 1400);
  });
}
