/// Where a store keeps files and how it downloads them: a folder on disk
/// and an HTTP client in `io.dart`, the browser's origin-private file
/// system and `fetch` in `web.dart`, memory in `testing.dart`.
library;

import 'package:tom_media_model/tom_media_model.dart';

/// Files under one root, addressed by `/`-separated paths relative to it.
abstract interface class ModelStorage {
  /// Whether a file is at [path].
  Future<bool> exists(String path);

  /// The size of the file at [path]; null when there is none.
  Future<int?> length(String path);

  /// A new file at [path], its folders made; a file there is replaced.
  Future<ModelFileSink> create(String path);

  /// The bytes of the file at [path].
  Stream<List<int>> read(String path);

  /// Moves the file at [from] to [to], replacing a file there.
  Future<void> rename(String from, String to);

  /// Deletes the file or folder at [path] with what it holds; nothing when
  /// there is none.
  Future<void> delete(String path);

  /// The names of what the folder at [folder] holds; empty when there is no
  /// such folder. `''` is the root.
  Future<List<String>> children(String folder);

  /// Where an engine opens the file at [path]: its absolute path on disk;
  /// in the browser, its path in the origin-private file system.
  String locate(String path);
}

/// A file being written.
abstract interface class ModelFileSink {
  Future<void> add(List<int> bytes);

  /// Ends the file; it is complete once this completes.
  Future<void> close();
}

/// A download under way: its length where the server says it, and its
/// bytes.
typedef ModelResponse = ({int? length, Stream<List<int>> bytes});

/// Fetches a URL.
abstract interface class ModelDownloader {
  /// The bytes at [url]; a [MediaFailed] naming the URL and the status when
  /// the server does not give them. Listening to the bytes stops when
  /// [cancel] is cancelled.
  Future<ModelResponse> get(
    Uri url, {
    TomCancellationToken cancel = TomCancellationToken.none,
  });
}
