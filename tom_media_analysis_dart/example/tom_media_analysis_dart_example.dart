// The signal figures of a WAV file and, for music, its tempo and key, from
// the command line: no Flutter, no platform code.
//
//   dart run example/tom_media_analysis_dart_example.dart sound.wav
//
// A WAV holding 16-bit integers or 32-bit floats is read in chunks of a
// tenth of a second and fed to both analyzers, which never hold the sound;
// with --json both results are printed as JSON.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:tom_media_analysis_dart/tom_media_analysis_dart.dart';

Future<void> main(List<String> args) async {
  final List<String> files = [
    for (final String a in args)
      if (!a.startsWith('--')) a,
  ];
  if (files.length != 1) {
    stderr.writeln('usage: <file.wav> [--json]');
    exitCode = 64;
    return;
  }
  final RandomAccessFile file = await File(files.single).open();
  try {
    final _Wav wav = await _Wav.read(file);
    final DartSignalAnalyzer analyzer = DartSignalAnalyzer(
      expected: wav.duration,
    );
    final DartMusicAnalyzer music = DartMusicAnalyzer();
    await for (final AudioChunk chunk in wav.chunks(file)) {
      analyzer.add(chunk);
      music.add(chunk);
    }
    final AudioAnalysis result = analyzer.finish();
    final MusicAnalysis tempoAndKey = music.finish();
    if (args.contains('--json')) {
      print(
        jsonEncode({'signal': result.toJson(), 'music': tempoAndKey.toJson()}),
      );
      return;
    }
    String fixed(double? v) => v == null ? '-' : v.toStringAsFixed(2);
    print('duration      ${result.duration}');
    print('peak          ${fixed(result.peakDbfs)} dBFS');
    print('true peak     ${fixed(result.truePeakDbtp)} dBTP');
    print('RMS           ${fixed(result.rmsDbfs)} dBFS');
    print('integrated    ${fixed(result.loudness.integrated)} LUFS');
    print('short-term    ${fixed(result.loudness.shortTermMax)} LUFS (max)');
    print('range         ${fixed(result.loudness.range)} LU');
    print('waveform      ${result.waveform!.min.length} buckets');
    print(
      'spectrogram   ${result.spectrogram!.columns.length} columns x '
      '${result.spectrogram!.bands} bands',
    );
    final MusicTempo? tempo = tempoAndKey.tempo;
    final MusicKeyEstimate? key = tempoAndKey.key;
    print(
      tempo == null
          ? 'tempo         none'
          : 'tempo         ${tempo.bpm.toStringAsFixed(1)} BPM, or '
                '${tempo.alternative.toStringAsFixed(1)} '
                '(confidence ${fixed(tempo.confidence)})',
    );
    print(
      key == null
          ? 'key           none'
          : 'key           ${key.key.name}, or ${key.alternative.name} '
                '(confidence ${fixed(key.confidence)})',
    );
  } finally {
    await file.close();
  }
}

/// The parts of a WAV header the example needs.
final class _Wav {
  _Wav(this.format, this.bits, this.isFloat, this.dataStart, this.dataBytes);

  final PcmFormat format;
  final int bits;
  final bool isFloat;
  final int dataStart;
  final int dataBytes;

  int get frameBytes => bits ~/ 8 * format.channels;

  Duration get duration => Duration(
    microseconds: dataBytes ~/ frameBytes * 1000000 ~/ format.sampleRate,
  );

  static Future<_Wav> read(RandomAccessFile file) async {
    final ByteData riff = ByteData.sublistView(await file.read(12));
    if (riff.lengthInBytes < 12 ||
        String.fromCharCodes(riff.buffer.asUint8List(0, 4)) != 'RIFF') {
      throw const FormatException('not a WAV file');
    }
    PcmFormat? format;
    int bits = 0;
    bool isFloat = false;
    while (true) {
      final Uint8List head = await file.read(8);
      if (head.length < 8) throw const FormatException('no data chunk');
      final String id = String.fromCharCodes(head.sublist(0, 4));
      final int size = ByteData.sublistView(head).getUint32(4, Endian.little);
      if (id == 'fmt ') {
        final ByteData fmt = ByteData.sublistView(await file.read(size));
        int tag = fmt.getUint16(0, Endian.little);
        if (tag == 0xFFFE) tag = fmt.getUint16(24, Endian.little);
        format = PcmFormat(
          sampleRate: fmt.getUint32(4, Endian.little),
          channels: fmt.getUint16(2, Endian.little),
        );
        bits = fmt.getUint16(14, Endian.little);
        isFloat = tag == 3;
        if (!(tag == 1 && bits == 16) && !(isFloat && bits == 32)) {
          throw FormatException('only 16-bit PCM and 32-bit float: $tag/$bits');
        }
      } else if (id == 'data') {
        if (format == null) throw const FormatException('data before fmt');
        return _Wav(format, bits, isFloat, await file.position(), size);
      } else {
        await file.setPosition(await file.position() + size + size % 2);
      }
    }
  }

  Stream<AudioChunk> chunks(RandomAccessFile file) async* {
    final int framesPerChunk = format.sampleRate ~/ 10;
    int frame = 0;
    int left = dataBytes;
    await file.setPosition(dataStart);
    while (left >= frameBytes) {
      final int want = (framesPerChunk * frameBytes).clamp(0, left);
      final Uint8List bytes = await file.read(want - want % frameBytes);
      if (bytes.isEmpty) break;
      left -= bytes.length;
      final ByteData data = ByteData.sublistView(bytes);
      final Float32List samples = Float32List(bytes.length * 8 ~/ bits);
      for (int i = 0; i < samples.length; i++) {
        samples[i] = isFloat
            ? data.getFloat32(i * 4, Endian.little)
            : data.getInt16(i * 2, Endian.little) / 32768;
      }
      yield AudioChunk(
        format: format,
        samples: samples,
        start: Duration(microseconds: frame * 1000000 ~/ format.sampleRate),
      );
      frame += samples.length ~/ format.channels;
    }
  }
}
