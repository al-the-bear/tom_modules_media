# The model store

How an application gets the model files a media engine needs, and what the
store guarantees about them.

## A catalogue entry

A model is a `MediaModel`: an id, a title, what it is for, where its files
come from (`baseUrl`), its licence (an SPDX identifier and a URL) and the
attribution the licence asks for. Its files come from `downloads`:

- `ModelDownload.file(name, size:, sha256:)` is a file published as it is
  used, stored under its own name.
- `ModelDownload.archive(name, size:, sha256:, files:)` is a `.tar.bz2`
  holding the files. Each `ModelFile` names the archive member it is
  (`member`) and the path it is stored under (`path`), with its own size
  and SHA-256.

The engine package that uses a model writes its catalogue entries; an
application takes them from there and seldom writes one itself.

## What `fetch` guarantees

- **Only on the application's call.** The store downloads nothing on its
  own.
- **A file is complete or absent.** Every file is written under its path
  with `.part` appended and renamed into place only once its size and
  SHA-256 are the catalogue's. A file that does not match fails the fetch
  with a `MediaFailed` naming the URL, the size and the digest; its
  temporary file is deleted.
- **A model is complete or not found.** A model's folder holds its files
  and `model.json`, the catalogue entry, written last. `find` answers a
  model only when `model.json` is there; `list` lists those models alone.
- **No second download.** A model already there is answered from the store.
  An archive whose files are all there with their sizes is skipped. Two
  calls of `fetch` for one model at once share one fetch.
- **A dropped connection is retried.** A request that fails before any
  byte arrives (a dropped connection, a server error) is asked again after
  a second and then two (`retries`, default 2); an answer that the file is
  not there or not allowed (HTTP 4xx) is final.
- **Cancellation.** The token stops the download; the fetch fails with
  `TomOperationCancelled` and leaves no temporary file.
- **Progress.** `onProgress` is told the bytes received of the whole
  model's downloads and the name of the download under way.

### Archives

An archive is unpacked as it streams: bzip2 and tar are read piece by
piece, the members the catalogue names are written and checked, every
other member is skipped, and the archive is never stored. Once every file
wanted is out the download stops, so the end of a large archive holding
other variants of the model is not downloaded. The archive's own SHA-256
is checked when it was read to its end; each kept file is always checked
against its own.

## The two halves

| Entry point | Storage | Downloads | `LocalModel.path` gives |
| --- | --- | --- | --- |
| `io.dart` | a folder on disk (`folderModelStore`) | `dart:io`'s `HttpClient`, redirects followed | the file's absolute path |
| `web.dart` | the origin-private file system (`browserModelStore`) | `fetch` | `opfs:<folder>/<model>/<file>` |
| `testing.dart` | memory | a map of URLs | `memory:<model>/<file>` |

The origin-private file system belongs to the page's origin: a model
fetched once stays for every later page load in that browser, until the
user clears the site's data or the application deletes it. An engine
running in the browser (`tom_media_sherpa`'s worker) opens the file by the
path after `opfs:`.

A program with a file system chooses the folder: an application's support
folder (`path_provider`'s `getApplicationSupportDirectory`) keeps models
across updates; a cache folder lets the system reclaim them.

## A mirror

`baseUrl` on the store replaces each model's catalogue URL: the store asks
`baseUrl` resolved against each download's name. An application that
serves the files from its own server sets it; the checksums are the
catalogue's all the same, so a mirror cannot hand out other files.

## A model the application keeps itself

An application that ships a model or downloads it its own way opens it with
`openModelFolder(model, folder)` (`io.dart`): every file the catalogue
names must be in the folder with its size, or a `MediaUnavailable` names
the ones that are not. `LocalModel.folder` opens one without the check.

## Licences

Every model names its licence. `licences()` gives a `ModelLicence` for each
model in the store, and `ModelLicence.toText()` the notice an application
shows on its licence page: the title, the attribution and the licence with
its URL. A model under CC-BY-4.0 asks for its attribution to be shown
wherever its output is used; an application shows the notice for every
model it fetched.
