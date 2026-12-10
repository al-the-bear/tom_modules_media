/// The native backend's Dart side over a scripted method channel: where the
/// platform's positions are put on the movie's timeline.
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_media_extract_platform/tom_media_extract_platform.dart';

const MethodChannel channel = MethodChannel('tom_media_extract_platform');

/// The macOS recording: its sound track's edit list holds an empty edit of
/// 3359 samples, then the media from 2112 (Apple's priming).
const String recording =
    '../tom_media_demo_kit/assets/extract/recorded_macos.mp4';

/// ffmpeg's fixture: one edit, the media from 1024.
const String fixture = '../tom_media_demo_kit/assets/extract/h264_aac.mp4';

/// A platform that answers [edits] and stamps its blocks of [frames]
/// frames [stamps], as Media Foundation does.
void script(String edits, List<int> stamps, {int frames = 1024}) {
  int read = 0;
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, (MethodCall call) async {
        switch (call.method) {
          case 'audioOpen':
            return {
              'handle': 1,
              'sampleRate': 44100,
              'channels': 1,
              'granule': 1024,
              'edits': edits,
            };
          case 'audioRead':
            if (read >= stamps.length) return <String, Object?>{};
            return {'position': stamps[read++], 'samples': Float32List(frames)};
          default:
            return null;
        }
      });
}

Future<List<int>> positions(String path, int count) async {
  final ChannelExtractBackend backend = ChannelExtractBackend(
    fileReader: (String p) => MemoryMediaByteReader(File(p).readAsBytesSync()),
  );
  final AudioOpened opened = await backend.audioOpen(
    path,
    start: Duration.zero,
    sampleRate: 16000,
  );
  final List<int> out = [];
  for (int i = 0; i < count; i++) {
    final AudioBlock? block = await backend.audioRead(
      opened.handle,
      frames: 1024,
    );
    if (block == null) break;
    out.add(block.position);
  }
  await backend.audioClose(opened.handle);
  return out;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Media Foundation with an empty edit: the media start applied, times '
      'before it clamped, the empty edit put in front', () async {
    script('mediaStartIfSeveral', [0, 0, 0, 960, 1984]);
    // On the movie's timeline the sound starts at 3359 - 2112 = 1247.
    expect(await positions(recording, 5), [1247, 2271, 3295, 4319, 5343]);
  });

  test('Media Foundation with one edit: the container\'s own times', () async {
    script('mediaStartIfSeveral', [0, 1024, 2048]);
    expect(await positions(fixture, 3), [-1024, 0, 1024]);
  });

  test('a decoder that ignores the edits: the lead-in taken off', () async {
    script('ignored', [0, 1024, 2048]);
    expect(await positions(recording, 3), [1247, 2271, 3295]);
  });

  test('a decoder on the movie\'s timeline: the positions as given', () async {
    script('applied', [1247, 2271]);
    expect(await positions(recording, 2), [1247, 2271]);
  });

  test('blocks stamped as the one before follow on from it: the frames '
      'of one packet (Media Foundation with AMR)', () async {
    // Four 160-frame AMR frames in each 640-frame sample, all four stamped
    // with the sample's time.
    script('applied', [0, 0, 0, 0, 640, 640, 640, 640, 1280], frames: 160);
    expect(await positions(recording, 9), [
      0,
      160,
      320,
      480,
      640,
      800,
      960,
      1120,
      1280,
    ]);
  });
}
