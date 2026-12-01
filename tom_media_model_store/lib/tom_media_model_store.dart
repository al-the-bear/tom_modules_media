/// Model files for the Tom media packages: fetched on the application's
/// call with progress and cancellation, checked against their SHA-256
/// before use, listed and deleted, with the licences and attributions of
/// what was fetched.
///
/// Plain Dart. The storage and the downloader are ports: `io.dart` has a
/// folder on disk and `dart:io`'s HTTP client, `web.dart` the browser's
/// origin-private file system and `fetch`, `testing.dart` memory.
library;

export 'package:tom_media_model/tom_media_model.dart'
    show
        JsonMap,
        MediaException,
        MediaFailed,
        MediaJsonException,
        MediaUnavailable,
        TomCancellationSource,
        TomCancellationToken,
        TomOperationCancelled;

export 'src/model.dart';
export 'src/ports.dart';
export 'src/store.dart';
