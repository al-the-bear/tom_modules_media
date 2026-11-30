/// The host in the browser.
library;

import 'dart:js_interop';

import 'package:tom_media_model/tom_media_model.dart';
import 'package:web/web.dart' as web;

import 'host.dart';
import 'platform.dart';
import 'wav.dart';

/// In the browser `record` keeps a recording as a blob and hands out its
/// URL; a WAV this package writes is held in memory.
final class WebRecordHost implements RecordHost {
  WebRecordHost();

  @override
  Future<String?> newRecordingPath(AudioFileFormat format) async => null;

  @override
  Future<List<String>> missingPrograms(RecorderPlatform platform) async =>
      const [];

  @override
  Future<WavSink> openWav(String? path) async => MemoryWavSink();

  @override
  Future<MediaByteReader?> reader(String location) async {
    try {
      final web.Response response = await web.window
          .fetch(location.toJS)
          .toDart;
      final JSArrayBuffer buffer = await response.arrayBuffer().toDart;
      return MemoryMediaByteReader(buffer.toDart.asUint8List());
    } on Object {
      return null;
    }
  }

  @override
  Future<void> delete(String location) async {
    if (location.startsWith('blob:')) web.URL.revokeObjectURL(location);
  }
}
