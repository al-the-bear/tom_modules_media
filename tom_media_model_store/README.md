# tom_media_model_store

> **Attribution.** The Tom Framework is developed by Peter Nicolai Alexis Kyaw.
> These packages are BSD-3-Clause licensed.

Model files for the Tom media packages. A speech engine needs files of
hundreds of megabytes that no application should ship inside its binary:
this package fetches them when the application asks, checks them, keeps
them, lists and deletes them, and gives their licences for the
application's licence page. Plain Dart: the same store runs in a program
with a file system and in the browser.

## Features

- **Fetched on the application's call.** Nothing is downloaded on its own:
  `fetch` downloads a model's files, with progress in bytes and a
  cancellation token. A model already there is not downloaded again;
  fetching one model twice at once is one download.
- **Checked before use.** Every file is written under a temporary name and
  renamed only once its size and SHA-256 are the catalogue's. A broken or
  cancelled download leaves no file an engine could open.
- **Release archives taken apart as they stream.** A model published as a
  `.tar.bz2` (as sherpa-onnx publishes its models) is unpacked while it
  downloads: only the files the catalogue names are kept, each checked
  against its own SHA-256, and the archive itself is never stored.
- **A folder on disk or the browser.** `io.dart` keeps models in a folder
  and downloads over `dart:io`; `web.dart` keeps them in the browser's
  origin-private file system (OPFS), so a model downloads once per
  browser, and downloads through `fetch`. That needs a browser with the
  origin-private file system (Chrome, Edge, Safari, Firefox 111 and
  later); the browser tests run in Chrome and Safari.
- **An application's own mirror.** `baseUrl` replaces each model's
  catalogue URL; the checksums hold all the same.
- **A model the application keeps itself.** `openModelFolder` opens a
  model from a folder by its path, every file checked to be there.
- **Licences.** Every model names its licence, the licence's URL and the
  attribution it asks for; `licences()` gives them for the models fetched.
- **Memory for tests.** `testing.dart` has storage and a downloader in
  memory.

## Installation

Add it from pub.dev:

```yaml
dependencies:
  tom_media_model_store: ^0.1.0
```

Inside the Tom workspace the packages are taken by path (`path: ../tom_media_model_store`).

## Quick start

```dart
import 'package:tom_media_model_store/io.dart';

Future<String> vadFile(String folder, MediaModel vad) async {
  final MediaModelStore store = folderModelStore(folder);
  final LocalModel local = await store.fetch(
    vad,
    onProgress: (p) => print('${(p.fraction * 100).round()} %'),
  );
  return local.path('silero_vad.onnx');
}
```

In the browser, `browserModelStore()` from `web.dart` takes the place of
`folderModelStore`; the path it gives starts with `opfs:` and is read by an
engine running in the browser. The whole example is
[example/tom_media_model_store_example.dart](example/tom_media_model_store_example.dart).

## Documentation

- [doc/model_store_guide.md](doc/model_store_guide.md): catalogues, the
  store's guarantees, the two halves, mirrors and licences.
- [doc/api/api_summary_index.md](doc/api/api_summary_index.md): the API
  summary.

## Licence check

Every package this one brings into an application, with its licence
(`dart pub deps --no-dev`, the `LICENSE` file of each, 2026-12-01); none is
GPL, AGPL or LGPL:

| Package | Version | Licence |
| --- | --- | --- |
| `tom_media_model`, `tom_basics` | 0.1.1, 3.4.0 | BSD-3-Clause |
| `crypto`, `web`, `async`, `collection`, `ffi`, `fixnum`, `http`, `http_parser`, `meta`, `path`, `source_span`, `stack_trace`, `string_scanner`, `term_glyph`, `typed_data`, `yaml_edit` | | BSD-3-Clause |
| `archive` | 4.7.1 | MIT; its inflate after zlib.js (MIT), deflate after JZLib (BSD-3-Clause), bzip2 after libbzip2 (bzip2 licence, BSD-style) |
| `posix`, `uuid`, `yaml` | 6.5.4, 4.6.0, 3.1.4 | MIT |

The package holds no model. A model's licence is in its catalogue entry,
which comes from the engine package that names it (for example
`tom_media_transcribe_sherpa`) and travels with the model into the store.

## License

BSD 3-Clause. See [LICENSE](LICENSE).
