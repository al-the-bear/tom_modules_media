import 'package:flutter/services.dart' show ByteData, rootBundle;

/// The fixtures the checks run on, one copy for every host: they are assets
/// of this package, so an application that takes the kit bundles them.
///
/// - `speech/`: FLEURS recordings with their transcripts (`<name>.wav`,
///   `<name>.txt`), 16 kHz mono.
/// - `analysis/`: the analysis fixtures with their reference figures
///   (`<name>.flac`, `<name>.json`).
/// - `extract/`: videos in four containers and two recordings, with a
///   README saying what each frame shows.
/// - `chain/`: the sample video of the whole chain with its transcript.
abstract final class DemoFixtures {
  /// Where the assets lie in an application's bundle.
  static const String root = 'packages/tom_media_demo_kit/assets';

  /// The bytes of the fixture at [path] (for example `speech/en_clean.wav`).
  static Future<ByteData> load(String path) => rootBundle.load('$root/$path');

  /// The text of the fixture at [path] (for example `speech/en_clean.txt`).
  static Future<String> loadString(String path) =>
      rootBundle.loadString('$root/$path');
}
