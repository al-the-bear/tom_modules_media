/// A file read piece by piece.
library;

import 'dart:io';
import 'dart:typed_data';

import 'media_header.dart';

/// A [MediaByteReader] over a file: each [read] opens it, reads at the
/// offset and closes it, so a header is read without loading the file.
final class FileMediaByteReader implements MediaByteReader {
  FileMediaByteReader(this.file) : length = file.lengthSync();

  /// A reader over the file at [path]; null when there is no such file.
  static FileMediaByteReader? open(String path) {
    final File file = File(path);
    return file.existsSync() ? FileMediaByteReader(file) : null;
  }

  final File file;

  @override
  final int length;

  @override
  Future<Uint8List> read(int offset, int count) async {
    if (offset >= length) return Uint8List(0);
    final RandomAccessFile handle = await file.open();
    try {
      await handle.setPosition(offset);
      return await handle.read(count);
    } finally {
      await handle.close();
    }
  }
}
