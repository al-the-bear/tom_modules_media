/// The extraction fixtures of `assets/extract/` (see its README), named and
/// opened as an extractor takes them.
library;

import 'package:flutter/services.dart' show ByteData;
import 'package:tom_media_extract/tom_media_extract.dart';

import '../fixtures.dart';

/// The files of `assets/extract/`: four fixtures of 10 seconds, 320x240,
/// 30 frames a second, a key frame every 2 s and a 440 Hz sine; and two
/// recordings made by `tom_media_capture_camera` (macOS: H.264 and AAC;
/// the Android emulator: H.264 and AMR-NB). The check reads them in this
/// order; a screen offers them to pick.
const List<String> extractFixtures = [
  'h264_aac.mp4',
  'hevc_aac.mov',
  'vp9_opus.webm',
  'h264_aac.mkv',
  'recorded_macos.mp4',
  'recorded_android.mp4',
];

/// Whether [name] is one of the four generated fixtures (frame numbers in
/// the picture, the 440 Hz tone) rather than a recording.
bool isGeneratedExtractFixture(String name) => !name.startsWith('recorded');

/// The extraction fixture [name] (one of [extractFixtures]) as a source an
/// extractor reads: its bytes, named, so every platform opens it the same
/// way whether it has files or not (a browser).
Future<MediaSource> loadExtractFixture(String name) async {
  final ByteData data = await DemoFixtures.load('extract/$name');
  return MediaSource.bytes(
    data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    name: name,
  );
}
