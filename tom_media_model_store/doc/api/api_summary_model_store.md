# Tom Media Model Store API Reference: Model Store Module

## Table of Contents

- [Overview](#overview)
- [Class Hierarchy](#class-hierarchy)
- [Classes](#classes)
- [Ports](#ports)
- [Implementations](#implementations)
- [Functions](#functions)

## Overview

The model store module fetches, checks, keeps, lists and deletes the model
files of the media engines, and gives their licences. The default entry
point is plain Dart; `io.dart` adds a folder on disk, `web.dart` the
browser's origin-private file system, `testing.dart` memory.

## Class Hierarchy

```text
MediaModel
ModelDownload
ModelFile
ModelLicence
ModelProgress
LocalModel
MediaModelStore
ModelStorage (interface)     ← FolderModelStorage, OpfsModelStorage, MemoryModelStorage
ModelFileSink (interface)
ModelDownloader (interface)  ← HttpModelDownloader, FetchModelDownloader, MemoryModelDownloader
```

## Classes

### MediaModel

A model's catalogue entry.

| Property | Type | Description |
| --- | --- | --- |
| `id` | `String` | The folder it is stored under. |
| `title` | `String` | Its name for people. |
| `purpose` | `String` | What it is for. |
| `baseUrl` | `Uri` | Where its downloads are, each resolved against it. |
| `downloads` | `List<ModelDownload>` | What is downloaded. |
| `licence` | `String` | SPDX identifier. |
| `licenceUrl` | `String` | The licence's text. |
| `attribution` | `String?` | The notice the licence asks for. |
| `files` | `List<ModelFile>` | Every file stored, across the downloads. |
| `downloadSize` | `int` | Bytes downloaded. |
| `size` | `int` | Bytes stored. |

| Method | Returns | Description |
| --- | --- | --- |
| `file` | `ModelFile` | The file stored under a path; a `StateError` when there is none. |
| `toJson` / `MediaModel.fromJson` | `JsonMap` / `MediaModel` | The entry as JSON (`model.json` in the store). |

### ModelDownload

One download of a model: `ModelDownload.file(name, size:, sha256:)` (stored
as it is) or `ModelDownload.archive(name, size:, sha256:, files:)` (a
`.tar.bz2` of which `files` are kept). Properties `name`, `size`, `sha256`,
`isArchive`, `files`; `ModelDownload.fromJson` and `toJson`.

### ModelFile

A file stored: `path` (under the model's folder), `size`, `sha256`,
`member` (its name inside an archive); `ModelFile.fromJson` and `toJson`.

### ModelLicence

`id`, `title`, `licence`, `licenceUrl`, `attribution`; `ModelLicence.of`
takes them from a model; `toText()` gives the notice as one block.

### ModelProgress

`received` and `total` bytes, the `download` under way, and `fraction`
(0 to 1). `ModelProgressCallback` is `void Function(ModelProgress)`.

### LocalModel

A model whose files are there.

| Member | Description |
| --- | --- |
| `LocalModel(model, locate)` | A model in a store, its files located by `locate`. |
| `LocalModel.folder(model, folder)` | A model in a folder on disk, unchecked. |
| `model` | The catalogue entry. |
| `path(path)` | Where an engine opens the file stored under `path`. |

`InstalledModel` is the record `({MediaModel model, int bytes})`.

### MediaModelStore

| Member | Description |
| --- | --- |
| `MediaModelStore(storage, downloader, {baseUrl, retries = 2})` | A store over a storage and a downloader; `baseUrl` replaces every model's; `retries` is how often a request that failed before any byte arrived is asked again (never after HTTP 4xx). |
| `find(model)` | `Future<LocalModel?>`: the model when it is complete in the store. |
| `fetch(model, {onProgress, cancel})` | `Future<LocalModel>`: the model, downloaded where it is not there; `MediaFailed` for a download or a check that fails, `TomOperationCancelled` when cancelled. |
| `list()` | `Future<List<InstalledModel>>`: the models in the store. |
| `delete(id)` | Deletes a model with its files. |
| `licences()` | `Future<List<ModelLicence>>`: the licences of the models in the store. |

## Ports

| Interface | Members |
| --- | --- |
| `ModelStorage` | `exists`, `length`, `create` (a `ModelFileSink`), `read`, `rename`, `delete`, `children`, `locate` — paths relative to the store's root, `/`-separated. |
| `ModelFileSink` | `add`, `close`. |
| `ModelDownloader` | `get(url, {cancel})`: `Future<ModelResponse>`, the record `({int? length, Stream<List<int>> bytes})`; `MediaFailed` for a status other than 200. |

## Implementations

| Entry point | Class | Description |
| --- | --- | --- |
| `io.dart` | `FolderModelStorage(root)` | Files under a folder on disk. |
| `io.dart` | `HttpModelDownloader({client})` | `dart:io`'s `HttpClient`, redirects followed. |
| `web.dart` | `OpfsModelStorage(root)` | Files under a folder of the origin-private file system; `locate` gives `opfs:<path>` (`opfsScheme`). |
| `web.dart` | `FetchModelDownloader()` | The browser's `fetch`, aborted on cancellation. |
| `testing.dart` | `MemoryModelStorage` | Files in the map `files`. |
| `testing.dart` | `MemoryModelDownloader(files, {chunk})` | Serves a map of URLs in chunks; `requests` lists what was asked; `failing` makes the next requests fail as a dropped connection; `breakingOff` makes the next answers break off halfway through the file. |

## Functions

| Function | Entry point | Description |
| --- | --- | --- |
| `folderModelStore(folder, {baseUrl})` | `io.dart` | A store in a folder, downloading over HTTP. |
| `openModelFolder(model, folder)` | `io.dart` | A model in a folder the application keeps itself; `MediaUnavailable` naming the files missing or of another size. |
| `browserModelStore({folder, baseUrl})` | `web.dart` | A store in the origin-private file system, downloading through `fetch`. |
