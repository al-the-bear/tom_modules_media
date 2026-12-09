/// A store in memory, for tests.
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:tom_media_model/tom_media_model.dart';

import 'ports.dart';

/// Files in a map.
final class MemoryModelStorage implements ModelStorage {
  /// The files, by path.
  final Map<String, Uint8List> files = {};

  @override
  Future<bool> exists(String path) async => files.containsKey(path);

  @override
  Future<int?> length(String path) async => files[path]?.length;

  @override
  Future<ModelFileSink> create(String path) async =>
      _MemorySink((Uint8List bytes) => files[path] = bytes);

  @override
  Stream<List<int>> read(String path) {
    final Uint8List? bytes = files[path];
    return bytes == null
        ? Stream.error(StateError('no file $path'))
        : Stream.value(bytes);
  }

  @override
  Future<void> rename(String from, String to) async {
    final Uint8List? bytes = files.remove(from);
    if (bytes == null) throw StateError('no file $from');
    files[to] = bytes;
  }

  @override
  Future<void> delete(String path) async {
    files.removeWhere((String k, _) => k == path || k.startsWith('$path/'));
  }

  @override
  Future<List<String>> children(String folder) async {
    final String prefix = folder.isEmpty ? '' : '$folder/';
    return {
      for (final String k in files.keys)
        if (k.startsWith(prefix)) k.substring(prefix.length).split('/').first,
    }.toList();
  }

  @override
  String locate(String path) => 'memory:$path';
}

final class _MemorySink implements ModelFileSink {
  _MemorySink(this._done);

  final void Function(Uint8List bytes) _done;
  final BytesBuilder _bytes = BytesBuilder(copy: false);

  @override
  Future<void> add(List<int> bytes) async => _bytes.add(bytes);

  @override
  Future<void> close() async => _done(_bytes.toBytes());
}

/// Serves [files] by URL, in chunks of [chunk] bytes; [requests] lists what
/// was asked.
final class MemoryModelDownloader implements ModelDownloader {
  MemoryModelDownloader(this.files, {this.chunk = 4096});

  final Map<Uri, List<int>> files;
  final int chunk;
  final List<Uri> requests = [];

  /// How many more requests fail as a dropped connection would.
  int failing = 0;

  /// How many more answers break off halfway through the file, as a
  /// connection closed while receiving data would.
  int breakingOff = 0;

  @override
  Future<ModelResponse> get(
    Uri url, {
    TomCancellationToken cancel = TomCancellationToken.none,
  }) async {
    requests.add(url);
    if (failing > 0) {
      failing--;
      throw MediaFailed(
        'The model cannot be downloaded.',
        detail: '$url: connection closed',
      );
    }
    final List<int>? bytes = files[url];
    if (bytes == null) {
      throw MediaFailed(
        'The model cannot be downloaded.',
        detail: '$url: HTTP 404',
      );
    }
    final bool breaks = breakingOff > 0;
    if (breaks) breakingOff--;
    Stream<List<int>> pieces() async* {
      for (int at = 0; at < bytes.length; at += chunk) {
        await Future<void>.delayed(Duration.zero);
        if (breaks && at >= bytes.length ~/ 2) {
          throw MediaFailed(
            'The model cannot be downloaded.',
            detail: '$url: connection closed while receiving data',
          );
        }
        yield bytes.sublist(at, (at + chunk).clamp(0, bytes.length));
      }
    }

    return (length: bytes.length, bytes: pieces());
  }
}
