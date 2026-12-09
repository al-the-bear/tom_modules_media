import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

/// Whether this platform can write the test hour.
const bool canGenerateTestHour = true;

/// Writes the test hour: a 440 Hz tone at -20 dBFS, 16-bit mono WAV at
/// [rate] Hz, [length] long (an hour, 115 MB at 16 kHz), into the
/// application's support folder, and answers its path. A video hour (a test
/// pattern with the tone) needs a video encoder, which none of the modules
/// has; the sound alone measures what an hour costs the extractor. A file
/// already there with the right size is kept.
Future<String> generateTestHour({
  Duration length = const Duration(hours: 1),
  int rate = 16000,
  void Function(double fraction)? onProgress,
}) async {
  final Directory folder = await getApplicationSupportDirectory();
  final int frames = length.inMilliseconds * rate ~/ 1000;
  final int dataBytes = frames * 2;
  final File file = File(
    '${folder.path}/test_${length.inMinutes}min_440hz.wav',
  );
  if (file.existsSync() && file.lengthSync() == 44 + dataBytes) {
    return file.path;
  }
  final IOSink out = file.openWrite();
  try {
    out.add(_header(rate, dataBytes));
    const double amplitude = 0.1 * 32767; // -20 dBFS
    final Int16List second = Int16List(rate);
    for (int i = 0; i < rate; i++) {
      // 440 whole periods in a second: every second the same.
      second[i] = (amplitude * math.sin(2 * math.pi * 440 * i / rate)).round();
    }
    final Uint8List bytes = second.buffer.asUint8List();
    final int seconds = frames ~/ rate;
    for (int s = 0; s < seconds; s++) {
      out.add(bytes);
      if (s % 60 == 0) {
        onProgress?.call(s / seconds);
        await out.flush();
      }
    }
    final int rest = frames - seconds * rate;
    if (rest > 0) out.add(bytes.sublist(0, rest * 2));
  } finally {
    await out.close();
  }
  onProgress?.call(1);
  return file.path;
}

Uint8List _header(int rate, int dataBytes) {
  final ByteData h = ByteData(44);
  void tag(int at, String s) {
    for (int i = 0; i < 4; i++) {
      h.setUint8(at + i, s.codeUnitAt(i));
    }
  }

  tag(0, 'RIFF');
  h.setUint32(4, 36 + dataBytes, Endian.little);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  h.setUint32(16, 16, Endian.little);
  h.setUint16(20, 1, Endian.little); // PCM
  h.setUint16(22, 1, Endian.little); // mono
  h.setUint32(24, rate, Endian.little);
  h.setUint32(28, rate * 2, Endian.little);
  h.setUint16(32, 2, Endian.little);
  h.setUint16(34, 16, Endian.little);
  tag(36, 'data');
  h.setUint32(40, dataBytes, Endian.little);
  return h.buffer.asUint8List();
}
