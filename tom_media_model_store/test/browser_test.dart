/// The store in the browser: the origin-private file system and `fetch`,
/// against a server the test starts (with CORS, as a mirror would serve).
@TestOn('browser')
library;

import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:stream_channel/stream_channel.dart';
import 'package:test/test.dart';
import 'package:tom_media_model_store/web.dart';

const String _server = '''
import 'dart:io';
import 'package:stream_channel/stream_channel.dart';

Future<void> hybridMain(StreamChannel<Object?> channel) async {
  final bytes = List<int>.generate(300000, (int i) => i * 13 & 255);
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((HttpRequest request) async {
    request.response.headers.set('Access-Control-Allow-Origin', '*');
    if (request.uri.path == '/m/vad.onnx') {
      request.response.add(bytes);
    } else {
      request.response.statusCode = 404;
    }
    await request.response.close();
  });
  channel.sink.add(server.port);
}
''';

void main() {
  final Uint8List bytes = Uint8List.fromList(
    List<int>.generate(300000, (int i) => i * 13 & 255),
  );
  late int port;

  setUpAll(() async {
    final StreamChannel<Object?> channel = spawnHybridCode(_server);
    port = await channel.stream.first as int;
  });

  MediaModel model() => MediaModel(
    id: 'vad',
    title: 'VAD',
    purpose: 'testing',
    baseUrl: Uri.parse('http://127.0.0.1:$port/m/'),
    licence: 'MIT',
    licenceUrl: 'https://opensource.org/license/mit',
    downloads: [
      ModelDownload.file(
        'vad.onnx',
        size: bytes.length,
        sha256: '${sha256.convert(bytes)}',
      ),
    ],
  );

  test('a model is fetched into the origin-private file system and found '
      'there by a second store, as after a reload', () async {
    final MediaModelStore store = browserModelStore(folder: 'store_test');
    await store.delete('vad');
    final LocalModel local = await store.fetch(model());
    expect(local.path('vad.onnx'), '${opfsScheme}store_test/vad/vad.onnx');

    final MediaModelStore again = browserModelStore(folder: 'store_test');
    expect(await again.find(model()), isNotNull);
    final OpfsModelStorage storage = OpfsModelStorage('store_test');
    final List<int> read = [
      for (final List<int> chunk in await storage.read('vad/vad.onnx').toList())
        ...chunk,
    ];
    expect(read, bytes);
    expect(
      await storage.children('vad'),
      unorderedEquals(['vad.onnx', 'model.json']),
    );
    expect((await again.list()).single.bytes, bytes.length);

    await again.delete('vad');
    expect(await again.find(model()), isNull);
    expect(await storage.children(''), isEmpty);
  });

  test('a file is renamed within its folder and into another one, keeping '
      'its bytes', () async {
    // The browser's `move(folder, name)`: Safari has no `move(name)`.
    final OpfsModelStorage storage = OpfsModelStorage('rename_test');
    await storage.delete('');
    final ModelFileSink sink = await storage.create('a/file.part');
    await sink.add(bytes);
    await sink.close();

    await storage.rename('a/file.part', 'a/file');
    expect(await storage.children('a'), ['file']);
    expect(await storage.length('a/file'), bytes.length);

    await storage.rename('a/file', 'b/moved');
    expect(await storage.children('a'), isEmpty);
    final List<int> read = [
      for (final List<int> chunk in await storage.read('b/moved').toList())
        ...chunk,
    ];
    expect(read, bytes);
    await storage.delete('');
  });

  test('a file the server does not have fails naming the URL', () async {
    final MediaModelStore store = browserModelStore(
      folder: 'store_test',
      baseUrl: Uri.parse('http://127.0.0.1:$port/nothing/'),
    );
    await expectLater(
      store.fetch(model()),
      throwsA(
        isA<MediaFailed>().having((e) => e.detail, 'detail', contains('404')),
      ),
    );
    expect(await OpfsModelStorage('store_test').children('vad'), isEmpty);
  });
}
