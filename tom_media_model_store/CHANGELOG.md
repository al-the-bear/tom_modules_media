# Changelog

## 0.1.0

The model store: `MediaModelStore` fetches a model's files on the
application's call with progress and cancellation, checks each against its
size and SHA-256 before renaming it into place, unpacks `.tar.bz2` release
archives as they stream, asks a failed request again, lists, deletes, and
gives the licences of the models fetched. `io.dart`: a folder on disk and `dart:io` downloads, and
`openModelFolder` for a model the application keeps itself. `web.dart`:
the browser's origin-private file system and `fetch`. `testing.dart`:
memory.
