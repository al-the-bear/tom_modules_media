/// [DemoStorage] through the demo's server (`tom_media_demo_server`): in a
/// browser served by it, the storage endpoints of the page's own origin
/// list, read and write the folder of the server's repository with the
/// server's GitHub token, which the browser never holds.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:tom_media_demo_kit/tom_media_demo_kit.dart';
import 'package:tom_media_model/tom_media_model.dart'
    show MediaBytesSource, MediaFileSource, MediaSource, MediaUrlSource;

import 'tom_demo_storage.dart' show demoStoragePath;

/// The server's storage API: `GET <api>` (the place), `GET <api>/media`,
/// `GET` / `PUT` / `DELETE <api>/file?path=`.
final class ServerDemoStorage implements DemoStorage {
  ServerDemoStorage({
    required this.api,
    required this.description,
    required this.device,
    this.maxObjectBytes,
    http.Client? client,
    DateTime Function()? clock,
  }) : _client = client ?? http.Client(),
       _clock = clock ?? DateTime.now;

  /// The API of the page's own origin: `/v1/storage`.
  static Uri apiOf(Uri page) => page.resolve('/v1/storage');

  /// The server's storage at [api], when it answers there; null otherwise
  /// (a page served by anything else).
  static Future<ServerDemoStorage?> probe(
    Uri api, {
    required String device,
    http.Client? client,
  }) async {
    final http.Client c = client ?? http.Client();
    try {
      final http.Response r = await c.get(api);
      if (r.statusCode != 200) return null;
      final Map<String, Object?> info =
          (jsonDecode(r.body) as Map<Object?, Object?>).cast();
      return ServerDemoStorage(
        api: api,
        description: '${info['description']} (through the demo server)',
        device: device,
        maxObjectBytes: info['maxObjectBytes'] as int?,
        client: c,
      );
    } on Object {
      return null;
    }
  }

  final Uri api;

  @override
  final String description;

  /// This device's folder name.
  final String device;

  /// The largest file the server's storage takes, when it says.
  final int? maxObjectBytes;

  final http.Client _client;
  final DateTime Function() _clock;

  Uri _file(String path) =>
      api.replace(path: '${api.path}/file', queryParameters: {'path': path});

  static String _failure(http.Response r) {
    try {
      final Object? body = jsonDecode(r.body);
      if (body is Map && body['error'] is String)
        return body['error']! as String;
    } on FormatException {
      // Not JSON: the status says it.
    }
    return 'the demo server answered ${r.statusCode}';
  }

  @override
  Future<List<String>> listMedia() async {
    final http.Response r = await _client.get(
      api.replace(path: '${api.path}/media'),
    );
    if (r.statusCode != 200) throw StateError(_failure(r));
    final Map<Object?, Object?> body =
        jsonDecode(r.body) as Map<Object?, Object?>;
    return [
      for (final Object? p in body['paths']! as List<Object?>) p! as String,
    ];
  }

  @override
  Future<MediaSource> open(String path) async {
    final http.Response r = await _client.get(_file(path));
    if (r.statusCode != 200) throw StateError(_failure(r));
    return MediaBytesSource(r.bodyBytes, name: path.split('/').last);
  }

  /// [name] as the server takes it: letters, digits, `.`, `_` and `-`.
  static String safeName(String name) => name
      .replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_')
      .replaceFirst(RegExp(r'^[._-]+'), '');

  @override
  Future<String> save(String name, Uint8List bytes) async {
    final int? most = maxObjectBytes;
    if (most != null && bytes.length > most) {
      throw StateError(
        '$name is ${(bytes.length / 1048576).toStringAsFixed(1)} MB; '
        '$description takes files up to ${(most / 1048576).round()} MB',
      );
    }
    final String path = demoStoragePath(device, safeName(name), _clock());
    final http.Response r = await _client.put(_file(path), body: bytes);
    if (r.statusCode != 200) throw StateError(_failure(r));
    return '$description: $path';
  }

  @override
  Future<String> saveSource(String name, MediaSource source) async =>
      switch (source) {
        MediaBytesSource(:final Uint8List bytes) => save(name, bytes),
        // A recording in a browser is a blob URL the page can read.
        MediaUrlSource(:final Uri uri) => save(
          name,
          (await _client.get(uri)).bodyBytes,
        ),
        MediaFileSource() => throw StateError(
          'a page has no file of this device to save',
        ),
      };
}
