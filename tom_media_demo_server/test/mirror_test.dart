// The model mirror: a file is kept only when its size and SHA-256 are the
// catalogue's, fetched once however many ask, and served with CORS headers.
@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';
import 'package:tom_media_demo_server/tom_media_demo_server.dart';

void main() {
  final Uint8List good = Uint8List.fromList(utf8.encode('a model file'));
  final MirrorFile file = MirrorFile(
    name: 'silero_vad.onnx',
    url: Uri.parse('https://upstream.test/silero_vad.onnx'),
    size: good.length,
    sha256: sha256.convert(good).toString(),
  );
  late Directory cache;
  late int asked;

  setUp(() async {
    cache = await Directory.systemTemp.createTemp('mirror_test');
    asked = 0;
  });
  tearDown(() => cache.delete(recursive: true));

  ModelMirror mirrorServing(List<int> body, {int status = 200}) => ModelMirror(
    catalogue: MirrorCatalogue([file]),
    cacheDirectory: cache,
    client: MockClient((http.Request request) async {
      asked++;
      expect(request.url, file.url);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      return http.Response.bytes(body, status);
    }),
  );

  Future<Response> get(ModelMirror m, String name, [String method = 'GET']) =>
      m.handle(Request(method, Uri.parse('https://demo.test/models/$name')));

  test(
    'a verified file is kept, served with CORS headers, fetched once',
    () async {
      final ModelMirror m = mirrorServing(good);
      final List<Response> answers = await Future.wait([
        get(m, file.name),
        get(m, file.name),
      ]);
      expect(asked, 1, reason: 'two requests at once are one fetch');
      for (final Response r in answers) {
        expect(r.statusCode, 200);
        expect(r.headers['access-control-allow-origin'], '*');
        expect(r.headers['content-length'], '${good.length}');
        expect(await r.read().expand((c) => c).toList(), good);
      }
      expect(File('${cache.path}/${file.name}').readAsBytesSync(), good);
      expect(
        cache.listSync().map((e) => e.path).where((p) => p.endsWith('.part')),
        isEmpty,
      );

      final Response again = await get(m, file.name);
      expect(again.statusCode, 200);
      expect(asked, 1, reason: 'a kept file is served from the disk');
    },
  );

  test('bytes with another SHA-256 are refused and nothing is kept', () async {
    final List<int> tampered = [...good]..[0] ^= 1;
    final ModelMirror m = mirrorServing(tampered);
    final Response r = await get(m, file.name);
    expect(r.statusCode, 502);
    expect(await r.readAsString(), contains('SHA-256'));
    expect(cache.listSync(), isEmpty);
    await expectLater(
      m.fileFor(file),
      throwsA(isA<MirrorVerificationException>()),
    );
    expect(asked, 2, reason: 'a refused file is fetched again next time');
  });

  test('bytes of another size are refused and nothing is kept', () async {
    final ModelMirror m = mirrorServing([...good, 0]);
    await expectLater(
      m.fileFor(file),
      throwsA(
        isA<MirrorVerificationException>().having(
          (e) => e.message,
          'message',
          contains('more than'),
        ),
      ),
    );
    expect(cache.listSync(), isEmpty);
  });

  test('an upstream error is a 502, nothing kept', () async {
    final ModelMirror m = mirrorServing(const [], status: 404);
    final Response r = await get(m, file.name);
    expect(r.statusCode, 502);
    expect(cache.listSync(), isEmpty);
  });

  test(
    'an unknown name is a 404; OPTIONS and HEAD answer without a fetch',
    () async {
      final ModelMirror m = mirrorServing(good);
      expect((await get(m, 'other.onnx')).statusCode, 404);
      expect((await get(m, '../models.json')).statusCode, 404);
      final Response options = await get(m, file.name, 'OPTIONS');
      expect(options.statusCode, 204);
      expect(options.headers['access-control-allow-origin'], '*');
      expect(asked, 0);
      final Response head = await get(m, file.name, 'HEAD');
      expect(head.statusCode, 200);
      expect(head.headers['content-length'], '${good.length}');
    },
  );

  test('prefetch fetches every file and says so', () async {
    final ModelMirror m = mirrorServing(good);
    final List<String> lines = [];
    await m.prefetch(lines.add);
    expect(lines, ['mirror: silero_vad.onnx ready (${good.length} bytes)']);
    expect(asked, 1);
  });

  test('models.json reads and names files under GitHub release URLs', () {
    final MirrorCatalogue c = MirrorCatalogue.fromJson(
      File('models.json').readAsStringSync(),
    );
    expect(c.files, hasLength(greaterThanOrEqualTo(7)));
    for (final MirrorFile f in c.files.values) {
      expect(f.url.host, 'github.com');
      expect(f.url.pathSegments.last, f.name);
      expect(f.sha256, matches(RegExp(r'^[0-9a-f]{64}$')));
    }
  });
}
