/// [DemoStorage] over the workspace's storage port (`tom_core_storage`):
/// a GitHub repository ([TomGitHubStorage]) or a folder on this device
/// ([TomLocalFileSystemStorage]), the same code for both.
library;

import 'dart:typed_data';

import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_media_demo_kit/tom_media_demo_kit.dart';
import 'package:tom_media_model/tom_media_model.dart'
    show MediaBytesSource, MediaFileSource, MediaSource, MediaUrlSource;

/// Runs a storage call, asking for a token and trying again while the
/// backend needs one (the app's `withTomTokenFlow`); a test runs it as is.
typedef TokenGuard = Future<T> Function<T>(Future<T> Function() action);

Future<T> _unguarded<T>(Future<T> Function() action) => action();

/// Where [name] of [device] goes when saved at [at]:
/// `<device>/<yyyy-mm-dd>/<HHmmss>_<name>` (UTC), in every storage.
String demoStoragePath(String device, String name, DateTime at) {
  final DateTime t = at.toUtc();
  String two(int v) => v.toString().padLeft(2, '0');
  final String day = '${t.year}-${two(t.month)}-${two(t.day)}';
  final String time = '${two(t.hour)}${two(t.minute)}${two(t.second)}';
  return '$device/$day/${time}_$name';
}

/// The demo's storage: one container, the `tom_media_demo` folder of a
/// repository or of a picked folder, whose files are listed whole and into
/// which every save commits one file, at
/// `<device>/<yyyy-mm-dd>/<HHmmss>_<name>` (UTC).
final class TomDemoStorage implements DemoStorage {
  TomDemoStorage({
    required this.storage,
    required this.base,
    required this.description,
    required this.device,
    required this.readFile,
    required this.keepFetched,
    TokenGuard? guard,
    DateTime Function()? clock,
  }) : _guard = guard ?? _unguarded,
       _clock = clock ?? DateTime.now;

  final TomStorage storage;

  /// The container's locator: `github:<owner>/<repo>/tom_media_demo` or a
  /// folder's path ending in `tom_media_demo`.
  final String base;

  @override
  final String description;

  /// This device's folder name.
  final String device;

  /// Reads a file of this device (a recording) whole.
  final Future<Uint8List> Function(String path) readFile;

  /// Keeps fetched bytes as a file of this device and answers its path.
  final Future<String> Function(String name, Uint8List bytes) keepFetched;

  final TokenGuard _guard;
  final DateTime Function() _clock;

  String _locatorOf(String path) => '$base/$path';

  @override
  Future<List<String>> listMedia() => _guard(() async {
    final List<TomStorageEntry> entries;
    try {
      entries = await storage.list(base);
    } on TomContainerNotFoundException {
      return const <String>[];
    }
    return [
      for (final TomStorageEntry e in entries)
        if (e.isFile && isDemoMedia(e.path)) e.path,
    ]..sort();
  });

  @override
  Future<MediaSource> open(String path) async {
    final Uint8List bytes = await _guard(
      () => storage.readBytes(_locatorOf(path)),
    );
    final String name = path.replaceAll('/', '_');
    return MediaSource.file(await keepFetched(name, bytes));
  }

  /// Where [name] goes when saved now: `<device>/<date>/<HHmmss>_<name>`.
  String pathFor(String name) => demoStoragePath(device, name, _clock());

  @override
  Future<String> save(String name, Uint8List bytes) {
    final int? most = storage.maxObjectBytes;
    if (most != null && bytes.length > most) {
      throw StateError(
        '$name is ${(bytes.length / 1048576).toStringAsFixed(1)} MB; '
        '$description takes files up to ${(most / 1048576).round()} MB',
      );
    }
    final String path = pathFor(name);
    return _guard(() async {
      // A save is a commit against the folder's head; another save that
      // landed in between moves it, and the commit is tried again on top.
      for (int attempt = 0; ; attempt++) {
        final String? head = await storage.headOf(base);
        try {
          await storage.commit(
            base,
            TomChangeset(writes: {path: bytes}),
            expectedHead: head,
            message: 'tom_media_demo: $path',
          );
          return '$description$path';
        } on TomCasConflictException {
          if (attempt >= 2) rethrow;
        }
      }
    });
  }

  @override
  Future<String> saveSource(String name, MediaSource source) async =>
      switch (source) {
        MediaFileSource(:final String path) => save(name, await readFile(path)),
        MediaBytesSource(:final Uint8List bytes) => save(name, bytes),
        MediaUrlSource() => throw StateError(
          'a recording at a URL is not on this device to be saved',
        ),
      };
}
