/// The store in a folder on disk, downloading over HTTP from a local server
/// that answers with a redirect first, as GitHub's release files do.
@TestOn('vm')
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:test/test.dart';
import 'package:tom_media_model_store/io.dart';

void main() {
  late Directory folder;
  late HttpServer server;
  final Uint8List bytes = Uint8List.fromList(
    List<int>.generate(100000, (int i) => i * 7 & 255),
  );

  setUp(() async {
    folder = await Directory.systemTemp.createTemp('model_store_test');
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((HttpRequest request) async {
      if (request.uri.path == '/release/vad.onnx') {
        await request.response.redirect(Uri.parse('/files/vad.onnx'));
      } else if (request.uri.path == '/files/vad.onnx') {
        request.response.add(bytes);
        await request.response.close();
      } else {
        request.response.statusCode = 404;
        await request.response.close();
      }
    });
  });

  tearDown(() async {
    await server.close(force: true);
    await folder.delete(recursive: true);
  });

  MediaModel model() => MediaModel(
    id: 'vad',
    title: 'VAD',
    purpose: 'testing',
    baseUrl: Uri.parse('http://127.0.0.1:${server.port}/release/'),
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

  test('a model is fetched into the folder through a redirect, and opened '
      'there by its path', () async {
    final MediaModelStore store = folderModelStore(folder.path);
    final LocalModel local = await store.fetch(model());
    expect(File(local.path('vad.onnx')).readAsBytesSync(), bytes);
    expect(
      Directory(
        '${folder.path}/vad',
      ).listSync().map((e) => e.uri.pathSegments.last).toSet(),
      {'vad.onnx', 'model.json'},
    );
    final LocalModel opened = await openModelFolder(
      model(),
      '${folder.path}/vad',
    );
    expect(opened.path('vad.onnx'), '${folder.path}/vad/vad.onnx');
    expect((await store.list()).single.model.id, 'vad');
  });

  test('a folder lacking a file is refused, naming it', () async {
    await expectLater(
      openModelFolder(model(), folder.path),
      throwsA(
        isA<MediaUnavailable>().having(
          (e) => e.detail,
          'detail',
          contains('vad.onnx'),
        ),
      ),
    );
  });

  test(
    'a server that does not have the file is a failure naming the URL',
    () async {
      final MediaModelStore store = folderModelStore(
        folder.path,
        baseUrl: Uri.parse('http://127.0.0.1:${server.port}/nothing/'),
      );
      await expectLater(
        store.fetch(model()),
        throwsA(
          isA<MediaFailed>().having((e) => e.detail, 'detail', contains('404')),
        ),
      );
    },
  );
}
