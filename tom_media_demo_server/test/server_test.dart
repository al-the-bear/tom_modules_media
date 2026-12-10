// The server as a browser meets it, over HTTPS with tom_core's development
// certificate: the web build at `/`, the mirror at `/models/`, the storage
// endpoints under `/v1/storage` writing into an in-memory GitHub, and
// `/health`.
@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';
import 'package:tom_core_server/tom_core_server.dart';
import 'package:tom_core_storage/github.dart';
import 'package:tom_github_api/testing.dart';
import 'package:tom_github_api/tom_github_api.dart';
import 'package:tom_media_demo_server/tom_media_demo_server.dart';

import '../bin/tom_media_demo_server.reflection.dart';

const String repo = 'al-the-bear/tom_tsm_demo_vault';

void main() {
  late Directory temp;
  late FakeGitHubServer github;
  late MediaDemoServerApp app;
  final Uint8List model = Uint8List.fromList(utf8.encode('model bytes'));

  setUpAll(() {
    initializeReflection();
    mediaDemoInitialize();
  });

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('media_demo_server_test');
    Directory('${temp.path}/web').createSync();
    File('${temp.path}/web/index.html').writeAsStringSync('<p>the demo</p>');
    File('${temp.path}/models.json').writeAsStringSync(
      jsonEncode([
        MirrorFile(
          name: 'silero_vad.onnx',
          url: Uri.parse('https://upstream.test/silero_vad.onnx'),
          size: model.length,
          sha256: sha256.convert(model).toString(),
        ).toJson(),
      ]),
    );
    github = FakeGitHubServer()..commitFiles(repo, {'README.md': 'vault'});
    TomBean.resetBeanContext();
    final MediaDemoServerConfiguration configuration =
        MediaDemoServerConfiguration(['port=0', 'host=127.0.0.1'])
          ..port = 0
          ..host = '127.0.0.1'
          ..listenToAnyIp = false
          ..exitOnShutdownSignal = false
          ..settings = MediaDemoSettings(
            webRoot: '${temp.path}/web',
            cacheDirectory: '${temp.path}/models',
            catalogue: '${temp.path}/models.json',
            prefetch: false,
          );
    app = await MediaDemoServerApp.start(
      configuration,
      storage: TomGitHubStorage.withClient(
        GitHubApiClient(
          token: 'test-token',
          httpClient: github.client,
          baseUrl: FakeGitHubServer.baseUrl,
          minMutativeInterval: Duration.zero,
        ),
      ),
      upstream: MockClient(
        (http.Request r) async => http.Response.bytes(model, 200),
      ),
      log: (_) {},
    );
  });

  tearDown(() async {
    await app.stop();
    await temp.delete(recursive: true);
  });

  Future<({int status, Map<String, String> headers, List<int> body})> send(
    String method,
    String path, {
    List<int>? body,
  }) async {
    final HttpClient client = HttpClient()
      // tom_core's development certificate is self-signed, for `localhost`.
      ..badCertificateCallback = (_, _, _) => true;
    try {
      final HttpClientRequest request = await client.openUrl(
        method,
        Uri.parse('https://127.0.0.1:${app.port}$path'),
      );
      if (body != null) request.add(body);
      final HttpClientResponse response = await request.close();
      final Map<String, String> headers = {};
      response.headers.forEach((k, v) => headers[k] = v.join(','));
      return (
        status: response.statusCode,
        headers: headers,
        body: await response.expand((c) => c).toList(),
      );
    } finally {
      client.close(force: true);
    }
  }

  Object? json(List<int> body) => jsonDecode(utf8.decode(body));

  test('serves HTTPS: the web build, its CSP, and /health', () async {
    final r = await send('GET', '/');
    expect(r.status, 200);
    expect(utf8.decode(r.body), '<p>the demo</p>');
    expect(r.headers['content-security-policy'], "frame-ancestors 'none'");
    expect((await send('GET', '/health')).status, 200);
    expect((await send('GET', '/nothing-here')).status, 404);
  });

  test('the mirror answers through the server, with CORS headers', () async {
    final r = await send('GET', '/models/silero_vad.onnx');
    expect(r.status, 200);
    expect(r.body, model);
    expect(r.headers['access-control-allow-origin'], '*');
    expect((await send('GET', '/models/unknown.onnx')).status, 404);
  });

  test(
    'the storage endpoints write, list, read and remove in the folder',
    () async {
      final info = json((await send('GET', '/v1/storage')).body)! as Map;
      expect(info['repository'], repo);
      expect(info['folder'], 'tom_media_demo');
      expect(info['description'], 'GitHub $repo, tom_media_demo/');
      expect(info.keys, isNot(contains('token')));

      expect(json((await send('GET', '/v1/storage/media')).body), {
        'paths': <Object?>[],
      });

      const String path = 'Web_Chrome/2026-12-10/120000_take.webm';
      final w = await send(
        'PUT',
        '/v1/storage/file?path=$path',
        body: [1, 2, 3],
      );
      expect(w.status, 200, reason: utf8.decode(w.body));
      expect(json(w.body), {'path': path});
      expect(github.fileAt(repo, 'tom_media_demo/$path'), isNotNull);
      await send(
        'PUT',
        '/v1/storage/file?path=Web_Chrome/r/report.md',
        body: utf8.encode('# report'),
      );

      expect(json((await send('GET', '/v1/storage/media')).body), {
        'paths': [path],
      });
      final read = await send('GET', '/v1/storage/file?path=$path');
      expect(read.status, 200);
      expect(read.body, [1, 2, 3]);

      expect((await send('DELETE', '/v1/storage/file?path=$path')).status, 200);
      expect(github.fileAt(repo, 'tom_media_demo/$path'), isNull);
      expect((await send('GET', '/v1/storage/file?path=$path')).status, 404);
    },
  );

  test('a path outside the folder is refused, nothing written', () async {
    for (final String bad in [
      '../README.md',
      '/etc/passwd',
      'a/../../README.md',
      '.hidden',
      'a//b',
    ]) {
      final r = await send(
        'PUT',
        '/v1/storage/file?path=${Uri.encodeQueryComponent(bad)}',
        body: [1],
      );
      expect(r.status, 400, reason: bad);
    }
    expect((await send('PUT', '/v1/storage/file', body: [1])).status, 400);
    expect(github.fileAt(repo, 'README.md'), 'vault');
  });

  test("none of the framework's own endpoints is reachable", () async {
    for (final String path in [
      '/openapi.json',
      '/ready',
      '/preferences',
      '/files/a/b/c',
      '/scim/v2/Users',
      '/v1/sync/pull',
      '/sync/pull',
      '/feature-flags',
    ]) {
      expect((await send('GET', path)).status, 404, reason: path);
    }
    expect((await send('POST', '/sync/pull', body: [1])).status, 404);
  });

  test('the health check answers 0 for the running server', () async {
    final int code = await mediaDemoHealthCheck(
      Uri.parse('https://127.0.0.1:${app.port}/health'),
    );
    expect(code, 0);
  });
}
