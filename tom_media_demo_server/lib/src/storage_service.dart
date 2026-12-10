// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The storage endpoints under `/v1/storage`:
///
/// | Endpoint | Answers |
/// | --- | --- |
/// | `GET /v1/storage` | the place: `{description, repository, folder, maxObjectBytes}` |
/// | `GET /v1/storage/media` | `{paths}`: the media files in the folder |
/// | `GET /v1/storage/file?path=<path>` | the file's bytes |
/// | `PUT /v1/storage/file?path=<path>` | writes the body as the file: `{path}` |
/// | `DELETE /v1/storage/file?path=<path>` | removes the file: `{path}` |
///
/// Paths are relative to the folder. Every endpoint is public in
/// `tom_core_server`'s sense: the server has no users; who may reach it is
/// the network's decision (the VPN).
library;

import 'dart:typed_data';

import 'package:shelf/shelf.dart';
import 'package:tom_core_server/tom_core_server.dart';

import 'app.dart' show mediaDemoJson;
import 'storage_api.dart';

/// The storage API.
@tomReflector
@TomService(version: 1)
abstract class MediaDemoStorageService {
  /// The place.
  @TomPublicAccess()
  @TomEndpoint(
    methods: [TomHttpMethod.get],
    uri: '/storage',
    consumes: TomMimeType.octetStream,
    produces: TomMimeType.json,
  )
  Future<Response> info(Request request);

  /// The media files.
  @TomPublicAccess()
  @TomEndpoint(
    methods: [TomHttpMethod.get],
    uri: '/storage/media',
    consumes: TomMimeType.octetStream,
    produces: TomMimeType.json,
  )
  Future<Response> media(Request request);

  /// One file's bytes.
  @TomPublicAccess()
  @TomEndpoint(
    methods: [TomHttpMethod.get],
    uri: '/storage/file',
    consumes: TomMimeType.octetStream,
    produces: TomMimeType.octetStream,
  )
  Future<Response> read(Request request);

  /// Writes one file.
  @TomPublicAccess()
  @TomEndpoint(
    methods: [TomHttpMethod.put],
    uri: '/storage/file',
    consumes: TomMimeType.octetStream,
    produces: TomMimeType.json,
  )
  Future<Response> write(Request request);

  /// Removes one file.
  @TomPublicAccess()
  @TomEndpoint(
    methods: [TomHttpMethod.delete],
    uri: '/storage/file',
    consumes: TomMimeType.octetStream,
    produces: TomMimeType.json,
  )
  Future<Response> delete(Request request);
}

/// The storage API over a [DemoStorageApi].
@tomReflector
@tomComponent
class MediaDemoStorageServer implements MediaDemoStorageService {
  MediaDemoStorageServer(this.api);

  final DemoStorageApi api;

  static String? _path(Request request) => request.url.queryParameters['path'];

  Future<Response> _answer(Future<Response> Function() body) async {
    try {
      return await body();
    } on DemoStorageRefused catch (e) {
      return mediaDemoJson({'error': e.message}, status: e.status);
    }
  }

  @override
  Future<Response> info(Request request) async => mediaDemoJson(api.info());

  @override
  Future<Response> media(Request request) =>
      _answer(() async => mediaDemoJson({'paths': await api.listMedia()}));

  @override
  Future<Response> read(Request request) => _answer(() async {
    final Uint8List bytes = await api.read(_path(request));
    return Response.ok(
      bytes,
      headers: {
        'content-type': 'application/octet-stream',
        'content-length': '${bytes.length}',
      },
    );
  });

  @override
  Future<Response> write(Request request) => _answer(() async {
    final String path = DemoStorageApi.checkPath(_path(request));
    final BytesBuilder body = BytesBuilder(copy: false);
    final int most = api.maxObjectBytes ?? 100 * 1048576;
    await for (final List<int> chunk in request.read()) {
      body.add(chunk);
      if (body.length > most) {
        throw DemoStorageRefused(
          413,
          '$path is larger than ${(most / 1048576).round()} MB, the most '
          '${api.description} takes',
        );
      }
    }
    await api.write(path, body.takeBytes());
    return mediaDemoJson({'path': path});
  });

  @override
  Future<Response> delete(Request request) => _answer(() async {
    final String path = DemoStorageApi.checkPath(_path(request));
    await api.delete(path);
    return mediaDemoJson({'path': path});
  });
}
