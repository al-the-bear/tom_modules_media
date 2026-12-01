/// A folder on disk as a store's storage, and HTTP over `dart:io`.
library;

import 'dart:async';
import 'dart:io';

import 'package:tom_media_model/tom_media_model.dart';

import '../model.dart';
import '../ports.dart';
import '../store.dart';

/// A store over the folder [folder]: downloads through `dart:io`'s
/// [HttpClient], from [baseUrl] where given.
MediaModelStore folderModelStore(String folder, {Uri? baseUrl}) =>
    MediaModelStore(
      FolderModelStorage(folder),
      HttpModelDownloader(),
      baseUrl: baseUrl,
    );

/// [model] in a folder the application keeps itself, opened by its path:
/// every file must be there with its catalogue size. Throws a
/// [MediaUnavailable] naming the files that are not.
Future<LocalModel> openModelFolder(MediaModel model, String folder) async {
  final List<String> missing = [];
  for (final ModelFile file in model.files) {
    final File f = File('$folder/${file.path}');
    if (!f.existsSync() || f.lengthSync() != file.size) {
      missing.add(file.path);
    }
  }
  if (missing.isNotEmpty) {
    throw MediaUnavailable(
      '${model.title} is not complete in $folder.',
      detail: 'missing or of another size: ${missing.join(', ')}',
    );
  }
  return LocalModel.folder(model, folder);
}

/// The files of a store in the folder [root].
final class FolderModelStorage implements ModelStorage {
  FolderModelStorage(this.root);

  final String root;

  String _abs(String path) => path.isEmpty ? root : '$root/$path';

  @override
  Future<bool> exists(String path) => File(_abs(path)).exists();

  @override
  Future<int?> length(String path) async {
    final File file = File(_abs(path));
    return await file.exists() ? file.length() : null;
  }

  @override
  Future<ModelFileSink> create(String path) async {
    final File file = File(_abs(path));
    await file.parent.create(recursive: true);
    return _FileSink(file.openWrite());
  }

  @override
  Stream<List<int>> read(String path) => File(_abs(path)).openRead();

  @override
  Future<void> rename(String from, String to) async {
    await File(_abs(from)).rename(_abs(to));
  }

  @override
  Future<void> delete(String path) async {
    final String abs = _abs(path);
    final FileSystemEntityType type = await FileSystemEntity.type(abs);
    switch (type) {
      case FileSystemEntityType.directory:
        await Directory(abs).delete(recursive: true);
      case FileSystemEntityType.notFound:
        return;
      default:
        await File(abs).delete();
    }
  }

  @override
  Future<List<String>> children(String folder) async {
    final Directory dir = Directory(_abs(folder));
    if (!await dir.exists()) return [];
    return [
      await for (final FileSystemEntity e in dir.list())
        e.uri.pathSegments.lastWhere((String s) => s.isNotEmpty),
    ];
  }

  @override
  String locate(String path) => _abs(path);
}

final class _FileSink implements ModelFileSink {
  _FileSink(this._sink);

  final IOSink _sink;

  @override
  Future<void> add(List<int> bytes) async {
    _sink.add(bytes);
    // Lets the file take the bytes before more arrive.
    await _sink.flush();
  }

  @override
  Future<void> close() => _sink.close();
}

/// Downloads over `dart:io`'s [HttpClient], following redirects (GitHub's
/// release files are redirects).
final class HttpModelDownloader implements ModelDownloader {
  HttpModelDownloader({HttpClient? client}) : _client = client ?? HttpClient();

  final HttpClient _client;

  @override
  Future<ModelResponse> get(
    Uri url, {
    TomCancellationToken cancel = TomCancellationToken.none,
  }) async {
    final HttpClientResponse response;
    try {
      response = await (await _client.getUrl(url)).close();
    } on Object catch (error) {
      throw MediaFailed(
        'The model cannot be downloaded.',
        detail: '$url: $error',
      );
    }
    if (response.statusCode != HttpStatus.ok) {
      await response.drain<void>().catchError((Object _) {});
      throw MediaFailed(
        'The model cannot be downloaded.',
        detail: '$url: HTTP ${response.statusCode}',
      );
    }
    return (
      length: response.contentLength < 0 ? null : response.contentLength,
      bytes: response,
    );
  }
}
