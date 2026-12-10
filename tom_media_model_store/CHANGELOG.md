# Changelog

## 0.1.2

Safari keeps models in the browser: a finished file is renamed with the
browser's `move(folder, name)`, which every browser with the
origin-private file system has. Safari has no `move(name)` and answered
it with "TypeError: Not enough arguments", so every archive failed there
with *The archive of … cannot be read.* A chunk handed to the browser's
file as a view of a larger buffer (as the archive decoder gives them) is
copied first: Safari writes a view's whole buffer, which made every model
file many times its size there. After each file the store checks the size
the storage holds, failing with *A file of … was not stored as it came.*
where they differ. A browser without the
origin-private file system (Firefox before 111) fails with
`MediaUnsupported` saying so, instead of a TypeError.

## 0.1.1

A download that breaks off while its bytes come (a connection closed
halfway through a large archive) is fetched again, as a request that fails
before any byte arrives already was, up to `retries` times; one that keeps
breaking off fails with *The download of … broke off.*, leaving no partial
file. `MemoryModelDownloader.breakingOff` makes answers break off halfway.

## 0.1.0

The model store: `MediaModelStore` fetches a model's files on the
application's call with progress and cancellation, checks each against its
size and SHA-256 before renaming it into place, unpacks `.tar.bz2` release
archives as they stream, asks a failed request again, lists, deletes, and
gives the licences of the models fetched. `io.dart`: a folder on disk and `dart:io` downloads, and
`openModelFolder` for a model the application keeps itself. `web.dart`:
the browser's origin-private file system and `fetch`. `testing.dart`:
memory.
