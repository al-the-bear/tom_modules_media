/// The browser's origin-private file system as a store's storage, and
/// `fetch` as its downloader.
library;

import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:tom_media_model/tom_media_model.dart';
import 'package:web/web.dart' as web;

import '../ports.dart';
import '../store.dart';

/// A store in the browser's origin-private file system, under the folder
/// [folder]: a model is downloaded once per browser, not once per page load.
/// Downloads through `fetch`, from [baseUrl] where given.
MediaModelStore browserModelStore({
  String folder = 'tom_media_models',
  Uri? baseUrl,
}) => MediaModelStore(
  OpfsModelStorage(folder),
  FetchModelDownloader(),
  baseUrl: baseUrl,
);

/// The prefix of the paths [OpfsModelStorage.locate] gives: an engine
/// running in the browser (`tom_media_sherpa`'s worker) reads the file from
/// the origin-private file system by the path after it.
const String opfsScheme = 'opfs:';

/// Files under the folder [root] of the origin-private file system.
final class OpfsModelStorage implements ModelStorage {
  OpfsModelStorage(this.root);

  final String root;

  List<String> _parts(String path) => [
    ...root.split('/'),
    ...path.split('/'),
  ].where((String p) => p.isNotEmpty).toList();

  /// The root of the origin-private file system; a browser without one
  /// (Firefox before 111) cannot keep models.
  Future<web.FileSystemDirectoryHandle> _top() {
    if (!(web.window.navigator.storage as JSObject).has('getDirectory')) {
      throw MediaUnsupported(
        'This browser cannot keep models: it has no origin-private file '
        'system. Use a current Chrome, Edge, Safari or Firefox.',
        detail: web.window.navigator.userAgent,
      );
    }
    return web.window.navigator.storage.getDirectory().toDart;
  }

  /// The folder [parts] lead to; null when it is not there and [create] is
  /// false.
  Future<web.FileSystemDirectoryHandle?> _folder(
    List<String> parts, {
    bool create = false,
  }) async {
    web.FileSystemDirectoryHandle at = await _top();
    for (final String part in parts) {
      try {
        at = await at
            .getDirectoryHandle(
              part,
              web.FileSystemGetDirectoryOptions(create: create),
            )
            .toDart;
      } on Object {
        return null;
      }
    }
    return at;
  }

  Future<web.FileSystemFileHandle?> _file(
    String path, {
    bool create = false,
  }) async {
    final List<String> parts = _parts(path);
    final web.FileSystemDirectoryHandle? folder = await _folder(
      parts.sublist(0, parts.length - 1),
      create: create,
    );
    if (folder == null) return null;
    try {
      return await folder
          .getFileHandle(
            parts.last,
            web.FileSystemGetFileOptions(create: create),
          )
          .toDart;
    } on Object {
      return null;
    }
  }

  @override
  Future<bool> exists(String path) async => await _file(path) != null;

  @override
  Future<int?> length(String path) async {
    final web.FileSystemFileHandle? handle = await _file(path);
    if (handle == null) return null;
    return (await handle.getFile().toDart).size;
  }

  @override
  Future<ModelFileSink> create(String path) async {
    final web.FileSystemFileHandle handle = (await _file(path, create: true))!;
    return _OpfsSink(await handle.createWritable().toDart);
  }

  @override
  Stream<List<int>> read(String path) async* {
    final web.FileSystemFileHandle? handle = await _file(path);
    if (handle == null) throw StateError('no file $path');
    final web.File file = await handle.getFile().toDart;
    const int piece = 4 << 20;
    for (int at = 0; at < file.size; at += piece) {
      final int end = at + piece < file.size ? at + piece : file.size;
      final JSArrayBuffer bytes = await file
          .slice(at, end)
          .arrayBuffer()
          .toDart;
      yield bytes.toDart.asUint8List();
    }
  }

  @override
  Future<void> rename(String from, String to) async {
    final web.FileSystemFileHandle? handle = await _file(from);
    if (handle == null) throw StateError('no file $from');
    final List<String> target = _parts(to);
    if ((handle as JSObject).has('move')) {
      // `move(folder, name)`, without a copy. Chrome also takes
      // `move(name)`; Safari takes only the two-argument form and answers
      // the other with "TypeError: Not enough arguments".
      final web.FileSystemDirectoryHandle folder = (await _folder(
        target.sublist(0, target.length - 1),
        create: true,
      ))!;
      await (handle as JSObject)
          .callMethod<JSPromise<JSAny?>>('move'.toJS, folder, target.last.toJS)
          .toDart;
      return;
    }
    final ModelFileSink sink = await create(to);
    await for (final List<int> chunk in read(from)) {
      await sink.add(chunk);
    }
    await sink.close();
    await delete(from);
  }

  @override
  Future<void> delete(String path) async {
    final List<String> parts = _parts(path);
    final web.FileSystemDirectoryHandle? folder = await _folder(
      parts.sublist(0, parts.length - 1),
    );
    if (folder == null) return;
    try {
      await folder
          .removeEntry(parts.last, web.FileSystemRemoveOptions(recursive: true))
          .toDart;
    } on Object {
      // Not there.
    }
  }

  @override
  Future<List<String>> children(String folder) async {
    final web.FileSystemDirectoryHandle? at = await _folder(_parts(folder));
    if (at == null) return [];
    // An async iterator over the names: `keys()`.
    final JSObject iterator = (at as JSObject).callMethod<JSObject>(
      'keys'.toJS,
    );
    final List<String> names = [];
    while (true) {
      final JSObject step = await iterator
          .callMethod<JSPromise<JSObject>>('next'.toJS)
          .toDart;
      if ((step.getProperty<JSBoolean?>('done'.toJS))?.toDart ?? false) break;
      names.add(step.getProperty<JSString>('value'.toJS).toDart);
    }
    return names;
  }

  @override
  String locate(String path) => '$opfsScheme${_parts(path).join('/')}';
}

final class _OpfsSink implements ModelFileSink {
  _OpfsSink(this._stream);

  final web.FileSystemWritableFileStream _stream;

  @override
  Future<void> add(List<int> bytes) =>
      _stream.write(_own(bytes).toJS as web.FileSystemWriteChunkType).toDart;

  /// [bytes] as a `Uint8Array` of its own buffer. Safari writes the whole
  /// buffer of a view handed to `write`, not the view's range, so a chunk
  /// that is a view (as the archive decoder gives) is copied first.
  static Uint8List _own(List<int> bytes) {
    if (bytes is Uint8List &&
        bytes.offsetInBytes == 0 &&
        bytes.lengthInBytes == bytes.buffer.lengthInBytes) {
      return bytes;
    }
    return Uint8List.fromList(bytes);
  }

  @override
  Future<void> close() => _stream.close().toDart;
}

/// Downloads through the browser's `fetch`, its body read piece by piece.
final class FetchModelDownloader implements ModelDownloader {
  @override
  Future<ModelResponse> get(
    Uri url, {
    TomCancellationToken cancel = TomCancellationToken.none,
  }) async {
    final web.AbortController abort = web.AbortController();
    unawaited(cancel.whenCancelled.then((_) => abort.abort()));
    final web.Response response;
    try {
      response = await web.window
          .fetch('$url'.toJS, web.RequestInit(signal: abort.signal))
          .toDart;
    } on Object catch (error) {
      throw MediaFailed(
        'The model cannot be downloaded.',
        detail: '$url: $error',
      );
    }
    if (!response.ok) {
      throw MediaFailed(
        'The model cannot be downloaded.',
        detail: '$url: HTTP ${response.status}',
      );
    }
    final String? length = response.headers.get('content-length');
    final web.ReadableStreamDefaultReader reader =
        response.body!.getReader() as web.ReadableStreamDefaultReader;
    Stream<List<int>> body() async* {
      while (true) {
        final web.ReadableStreamReadResult step = await reader.read().toDart;
        if (step.done) break;
        yield (step.value! as JSUint8Array).toDart;
      }
    }

    return (
      length: length == null ? null : int.tryParse(length),
      bytes: body(),
    );
  }
}
