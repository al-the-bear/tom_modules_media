/// The host for a program with a file system.
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:tom_media_model/io.dart';

import 'host.dart';
import 'platform.dart';
import 'wav.dart';

/// Recordings are files in [folder]; on Linux the programs `record` runs
/// are looked for on the `PATH`.
final class IoRecordHost implements RecordHost {
  IoRecordHost({required this.folder, Map<String, String>? environment})
    : _environment = environment ?? Platform.environment;

  /// Where recordings are written; created when missing.
  final String folder;

  final Map<String, String> _environment;
  int _count = 0;

  @override
  Future<String?> newRecordingPath(AudioFileFormat format) async {
    await Directory(folder).create(recursive: true);
    final int stamp = DateTime.now().microsecondsSinceEpoch;
    return '$folder${Platform.pathSeparator}'
        'recording_${stamp}_${_count++}.${format.extension}';
  }

  @override
  Future<List<String>> missingPrograms(RecorderPlatform platform) async {
    if (platform != RecorderPlatform.linux) return const [];
    return [
      for (final String program in const ['parecord', 'pactl', 'ffmpeg'])
        if (!isOnPath(program)) program,
    ];
  }

  /// Whether an executable [program] is in a folder of the `PATH`.
  bool isOnPath(String program) {
    final String path = _environment['PATH'] ?? '';
    final String separator = Platform.isWindows ? ';' : ':';
    for (final String dir in path.split(separator)) {
      if (dir.isEmpty) continue;
      if (File('$dir${Platform.pathSeparator}$program').existsSync()) {
        return true;
      }
    }
    return false;
  }

  @override
  Future<WavSink> openWav(String? path) async {
    if (path == null) return MemoryWavSink();
    return FileWavSink.open(path);
  }

  @override
  Future<MediaByteReader?> reader(String location) async {
    return FileMediaByteReader.open(location);
  }

  @override
  Future<void> delete(String location) async {
    final File file = File(location);
    if (file.existsSync()) await file.delete();
  }
}

/// A WAV written to a file as the sound arrives: a header of zeros first,
/// the real header over it at [close].
final class FileWavSink implements WavSink {
  FileWavSink._(this.path, this._file);

  /// Opens [path] for writing, replacing what is there.
  static Future<FileWavSink> open(String path) async {
    final RandomAccessFile file = await File(path).open(mode: FileMode.write);
    await file.writeFrom(Uint8List(44));
    return FileWavSink._(path, file);
  }

  final String path;
  final RandomAccessFile _file;
  int _length = 0;
  Future<void> _writing = Future<void>.value();

  @override
  void add(Uint8List pcm16) {
    _length += pcm16.length;
    _writing = _writing.then((_) => _file.writeFrom(pcm16));
  }

  @override
  Future<MediaSource> close(PcmFormat format) async {
    await _writing;
    await _file.setPosition(0);
    await _file.writeFrom(wavHeader(format, _length));
    await _file.close();
    return MediaSource.file(path);
  }

  @override
  Future<void> discard() async {
    await _writing;
    await _file.close();
    final File file = File(path);
    if (file.existsSync()) await file.delete();
  }
}
