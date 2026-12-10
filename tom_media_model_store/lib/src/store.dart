/// Fetching, checking, listing and deleting models.
library;

import 'dart:async';
import 'dart:convert';

import 'package:archive/archive.dart'
    show BZip2DecoderConverter, TarDecoderTransformer, TarEntry, TarEntryType;
import 'package:crypto/crypto.dart' show Digest, sha256;
import 'package:tom_media_model/tom_media_model.dart';

import 'model.dart';
import 'ports.dart';

/// A model whose files are there: where the engine opens each.
final class LocalModel {
  /// A model in a store, its files located by [locate].
  LocalModel(this.model, String Function(String path) locate)
    : _locate = locate;

  /// A model whose files lie in [folder] (a path on disk) under their
  /// catalogue paths: one the application keeps itself, opened by its path.
  /// Nothing is checked; `openModelFolder` in `io.dart` checks.
  LocalModel.folder(this.model, String folder)
    : _locate = ((String path) => '$folder/$path');

  final MediaModel model;
  final String Function(String path) _locate;

  /// Where the engine opens the file whose catalogue path is [path].
  String path(String path) => _locate(model.file(path).path);

  @override
  String toString() => 'LocalModel(${model.id})';
}

/// A model in a store, as [MediaModelStore.list] finds it.
typedef InstalledModel = ({MediaModel model, int bytes});

/// Models fetched on the application's call into a [ModelStorage]: a folder
/// on disk (`io.dart`) or the browser's origin-private file system
/// (`web.dart`), so a model is downloaded once, not once per start.
///
/// Every file is written under a temporary name and renamed once its size
/// and SHA-256 are the catalogue's, so a broken download is never opened. A
/// model's folder holds its files and `model.json`, written last: a folder
/// without it is a fetch that did not finish.
final class MediaModelStore {
  MediaModelStore(
    this.storage,
    this.downloader, {
    this.baseUrl,
    this.retries = 2,
  });

  final ModelStorage storage;
  final ModelDownloader downloader;

  /// Where downloads come from instead of each model's catalogue URL (an
  /// application's own mirror); the checksums hold all the same.
  final Uri? baseUrl;

  /// How often a request that failed is asked again: before any byte
  /// arrived (a refused connection, a server error), or while the bytes
  /// came (a connection closed halfway; that download starts again).
  final int retries;

  static const String _manifest = 'model.json';
  static const String _partial = '.part';

  final Map<String, Future<LocalModel>> _fetching = {};

  /// [model] when it is in the store with every file there; null otherwise.
  Future<LocalModel?> find(MediaModel model) async {
    if (!await storage.exists('${model.id}/$_manifest')) {
      return null;
    }
    for (final ModelFile file in model.files) {
      if (await storage.length('${model.id}/${file.path}') != file.size) {
        return null;
      }
    }
    return _local(model);
  }

  /// [model], fetched where it is not in the store yet. [onProgress] is told
  /// the bytes received; [cancel] stops the download, leaving no file that
  /// was not checked. Fetching the same model twice at once is one fetch.
  ///
  /// Throws a [MediaFailed] when a download fails or a file is not what the
  /// catalogue says, a [TomOperationCancelled] when cancelled.
  Future<LocalModel> fetch(
    MediaModel model, {
    ModelProgressCallback? onProgress,
    TomCancellationToken cancel = TomCancellationToken.none,
  }) async {
    // Runs to the first await synchronously: a second call made at once
    // finds this fetch in the map.
    final Future<LocalModel>? running = _fetching[model.id];
    if (running != null) return running;
    final Future<LocalModel> fetching = _fetch(model, onProgress, cancel);
    _fetching[model.id] = fetching;
    try {
      return await fetching;
    } finally {
      // The removed value is the fetch awaited above.
      unawaited(_fetching.remove(model.id));
    }
  }

  Future<LocalModel> _fetch(
    MediaModel model,
    ModelProgressCallback? onProgress,
    TomCancellationToken cancel,
  ) async {
    final LocalModel? there = await find(model);
    if (there != null) return there;
    int received = 0;
    final int total = model.downloadSize;
    for (final ModelDownload download in model.downloads) {
      if (await _haveAll(model, download)) {
        received += download.size;
        onProgress?.call(
          ModelProgress(
            received: received,
            total: total,
            download: download.name,
          ),
        );
        continue;
      }
      final int before = received;
      void got(int bytes) {
        received = before + bytes;
        onProgress?.call(
          ModelProgress(
            received: received,
            total: total,
            download: download.name,
          ),
        );
      }

      for (int attempt = 0; ; attempt++) {
        try {
          if (download.isArchive) {
            await _archive(model, download, got, cancel);
          } else {
            await _file(model, download, got, cancel);
          }
          break;
        } on _BrokenOff catch (e) {
          if (attempt >= retries || cancel.isCancelled) {
            throw MediaFailed(
              'The download of ${model.title} broke off.',
              detail: '${_url(model, download)}: ${e.error}',
            );
          }
          got(0);
          await _pause(attempt, cancel);
        }
      }
      received = before + download.size;
    }
    await _write(
      '${model.id}/$_manifest',
      utf8.encode(const JsonEncoder.withIndent('  ').convert(model.toJson())),
    );
    return _local(model);
  }

  Future<bool> _haveAll(MediaModel model, ModelDownload download) async {
    for (final ModelFile file in download.files) {
      if (await storage.length('${model.id}/${file.path}') != file.size) {
        return false;
      }
    }
    return true;
  }

  Uri _url(MediaModel model, ModelDownload download) {
    final Uri base = baseUrl ?? model.baseUrl;
    final String text = '$base';
    return Uri.parse(
      text.endsWith('/') ? text : '$text/',
    ).resolve(download.name);
  }

  /// The bytes of [download], counted, hashed and checked for [cancel].
  Future<
    ({Stream<List<int>> bytes, Future<Digest> digest, bool Function() finished})
  >
  _open(
    MediaModel model,
    ModelDownload download,
    void Function(int bytes) got,
    TomCancellationToken cancel,
  ) async {
    final Uri url = _url(model, download);
    final ModelResponse response = await _get(url, cancel);
    final _Hash hash = _Hash();
    int count = 0;
    // An error while the bytes come is the connection breaking off; the
    // download is fetched again (see [retries]).
    final Stream<List<int>> arriving = response.bytes.handleError(
      (Object error) => throw _BrokenOff(error),
      test: (dynamic error) =>
          error is! TomOperationCancelled && error is! _BrokenOff,
    );
    final Stream<List<int>> bytes = arriving.map((List<int> chunk) {
      if (cancel.isCancelled) {
        throw TomOperationCancelled('fetch ${model.id}', cancel.reason);
      }
      hash.add(chunk);
      count += chunk.length;
      got(count);
      return chunk;
    });
    return (
      bytes: _closing(bytes, hash.close),
      digest: hash.digest,
      finished: () => hash.isClosed,
    );
  }

  /// [url], asked again up to [retries] times when the request fails
  /// before any byte arrives (a dropped connection, a server error), a
  /// second and then two after; an answer that the file is not there or
  /// not allowed (HTTP 4xx) is final.
  Future<ModelResponse> _get(Uri url, TomCancellationToken cancel) async {
    for (int attempt = 0; ; attempt++) {
      try {
        return await downloader.get(url, cancel: cancel);
      } on MediaFailed catch (e) {
        final bool refused = RegExp(r'HTTP 4\d\d').hasMatch(e.detail ?? '');
        if (refused || attempt >= retries || cancel.isCancelled) rethrow;
        await _pause(attempt, cancel);
      }
    }
  }

  Future<void> _file(
    MediaModel model,
    ModelDownload download,
    void Function(int bytes) got,
    TomCancellationToken cancel,
  ) async {
    final ModelFile file = download.files.single;
    final opened = await _open(model, download, got, cancel);
    await _store(model, file, opened.bytes, '${_url(model, download)}');
  }

  Future<void> _archive(
    MediaModel model,
    ModelDownload download,
    void Function(int bytes) got,
    TomCancellationToken cancel,
  ) async {
    final Map<String, ModelFile> wanted = {
      for (final ModelFile f in download.files) f.member ?? f.path: f,
    };
    final opened = await _open(model, download, got, cancel);
    final Stream<TarEntry> entries = opened.bytes
        .transform(const BZip2DecoderConverter())
        .transform(const TarDecoderTransformer());
    final Set<String> stored = {};
    try {
      await for (final TarEntry entry in entries) {
        final ModelFile? file = wanted[_member(entry.name)];
        if (file == null || entry.type != TarEntryType.file) {
          continue;
        }
        await _store(
          model,
          file,
          entry.content,
          '${_url(model, download)}:${entry.name}',
        );
        stored.add(file.path);
        if (stored.length == wanted.length) {
          break;
        }
      }
    } on TomOperationCancelled {
      rethrow;
    } on _BrokenOff {
      rethrow;
    } on MediaException {
      rethrow;
    } on Object catch (error) {
      throw MediaFailed(
        'The archive of ${model.title} cannot be read.',
        detail: '${_url(model, download)}: $error',
      );
    }
    // Each kept file was checked against its own SHA-256; the archive's is
    // checked where the archive was read to its end (the reading stops once
    // every file wanted is out).
    if (opened.finished()) {
      final String digest = '${await opened.digest}';
      if (digest != download.sha256) {
        for (final ModelFile f in download.files) {
          await storage.delete('${model.id}/${f.path}');
        }
        throw MediaFailed(
          'The archive of ${model.title} is not the one the catalogue names.',
          detail:
              '${_url(model, download)}: SHA-256 $digest, expected '
              '${download.sha256}',
        );
      }
    }
    final List<String> missing = [
      for (final ModelFile f in download.files)
        if (!stored.contains(f.path)) f.member ?? f.path,
    ];
    if (missing.isNotEmpty) {
      throw MediaFailed(
        'The archive of ${model.title} lacks files the catalogue names.',
        detail: '${_url(model, download)}: ${missing.join(', ')}',
      );
    }
  }

  /// The wait before asking again: a second, then two; throws when [cancel]
  /// ends it.
  static Future<void> _pause(int attempt, TomCancellationToken cancel) async {
    await Future.any<Object?>([
      Future<void>.delayed(Duration(seconds: attempt + 1)),
      cancel.whenCancelled,
    ]);
    if (cancel.isCancelled) {
      throw TomOperationCancelled('fetch', cancel.reason);
    }
  }

  /// `./a/b` and `a/b` are the same member.
  static String _member(String name) =>
      name.startsWith('./') ? name.substring(2) : name;

  /// Writes [bytes] to [file]'s temporary name, and renames it to the file
  /// once its size and SHA-256 are the catalogue's.
  Future<void> _store(
    MediaModel model,
    ModelFile file,
    Stream<List<int>> bytes,
    String from,
  ) async {
    final String path = '${model.id}/${file.path}';
    final String partial = '$path$_partial';
    final ModelFileSink sink = await storage.create(partial);
    final _Hash hash = _Hash();
    int size = 0;
    try {
      await for (final List<int> chunk in bytes) {
        hash.add(chunk);
        size += chunk.length;
        await sink.add(chunk);
      }
      await sink.close();
      hash.close();
      final String digest = '${await hash.digest}';
      if (size != file.size || digest != file.sha256) {
        throw MediaFailed(
          'A file of ${model.title} is not the one the catalogue names.',
          detail:
              '$from: $size bytes, SHA-256 $digest; expected ${file.size} '
              'bytes, ${file.sha256}',
        );
      }
      // What the storage holds, not only what was handed to it: a storage
      // that writes more than it is given (Safari, writing a view's whole
      // buffer) would otherwise keep a broken file under the right name.
      final int? kept = await storage.length(partial);
      if (kept != file.size) {
        throw MediaFailed(
          'A file of ${model.title} was not stored as it came.',
          detail: '$from: $kept bytes stored, ${file.size} written',
        );
      }
    } on Object {
      await sink.close().catchError((Object _) {});
      await storage.delete(partial);
      rethrow;
    }
    await storage.rename(partial, path);
  }

  Future<void> _write(String path, List<int> bytes) async {
    final ModelFileSink sink = await storage.create('$path$_partial');
    await sink.add(bytes);
    await sink.close();
    await storage.rename('$path$_partial', path);
  }

  LocalModel _local(MediaModel model) =>
      LocalModel(model, (String path) => storage.locate('${model.id}/$path'));

  /// The models in the store, with the bytes each takes.
  Future<List<InstalledModel>> list() async {
    final List<InstalledModel> out = [];
    for (final String id in await storage.children('')) {
      final MediaModel? model = await _read(id);
      if (model != null) out.add((model: model, bytes: model.size));
    }
    out.sort((a, b) => a.model.id.compareTo(b.model.id));
    return out;
  }

  Future<MediaModel?> _read(String id) async {
    if (!await storage.exists('$id/$_manifest')) return null;
    try {
      final String text = await utf8.decodeStream(
        storage.read('$id/$_manifest'),
      );
      return MediaModel.fromJson(
        (jsonDecode(text) as Map<Object?, Object?>).cast(),
      );
    } on Object {
      return null;
    }
  }

  /// Deletes the model [id] with its files.
  Future<void> delete(String id) => storage.delete(id);

  /// The licences and attributions of the models in the store, for the
  /// application's licence page.
  Future<List<ModelLicence>> licences() async => [
    for (final InstalledModel m in await list()) ModelLicence.of(m.model),
  ];
}

/// The source stream with [onDone] run when it ends.
Stream<List<int>> _closing(Stream<List<int>> source, void Function() onDone) =>
    source.transform(
      StreamTransformer<List<int>, List<int>>.fromHandlers(
        handleDone: (EventSink<List<int>> sink) {
          onDone();
          sink.close();
        },
      ),
    );

/// A SHA-256 fed piece by piece.
final class _Hash {
  _Hash() {
    _input = sha256.startChunkedConversion(_sink);
  }

  final _DigestSink _sink = _DigestSink();
  late final ByteConversionSink _input;
  bool _closed = false;

  void add(List<int> bytes) => _input.add(bytes);

  bool get isClosed => _closed;

  void close() {
    if (_closed) return;
    _closed = true;
    _input.close();
  }

  Future<Digest> get digest => _sink.value.future;
}

final class _DigestSink implements Sink<Digest> {
  final Completer<Digest> value = Completer<Digest>();

  @override
  void add(Digest data) => value.complete(data);

  @override
  void close() {}
}

/// A download that broke off while its bytes came: [error] is what the
/// connection reported.
final class _BrokenOff implements Exception {
  _BrokenOff(this.error);
  final Object error;

  @override
  String toString() => 'the download broke off: $error';
}
