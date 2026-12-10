// The browser's storage through the demo server: what it asks the server's
// `/v1/storage` endpoints, and what it makes of the answers.

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tom_media_demo/storage/server_storage.dart';
import 'package:tom_media_model/tom_media_model.dart';

void main() {
  final Uri page = Uri.parse('https://10.8.0.1:47920/#/storage');
  final Uri api = ServerDemoStorage.apiOf(page);
  final Map<String, Uint8List> files = {};
  final List<String> asked = [];

  http.Client server({int infoStatus = 200}) =>
      MockClient((http.Request r) async {
        asked.add('${r.method} ${r.url.path}?${r.url.query}');
        if (r.url.path == '/v1/storage') {
          return http.Response(
            jsonEncode({
              'description':
                  'GitHub al-the-bear/tom_tsm_demo_vault, '
                  'tom_media_demo/',
              'maxObjectBytes': 16,
            }),
            infoStatus,
          );
        }
        if (r.url.path == '/v1/storage/media') {
          return http.Response(jsonEncode({'paths': files.keys.toList()}), 200);
        }
        final String? path = r.url.queryParameters['path'];
        switch (r.method) {
          case 'PUT':
            files[path!] = r.bodyBytes;
            return http.Response(jsonEncode({'path': path}), 200);
          case 'GET':
            final Uint8List? b = files[path];
            return b == null
                ? http.Response(jsonEncode({'error': 'no file $path'}), 404)
                : http.Response.bytes(b, 200);
        }
        return http.Response('', 405);
      });

  setUp(() {
    files.clear();
    asked.clear();
  });

  test("the API is the page's own origin's /v1/storage", () {
    expect(api.toString(), 'https://10.8.0.1:47920/v1/storage');
  });

  test('probe reads the place; a page served elsewhere has none', () async {
    final ServerDemoStorage? s = await ServerDemoStorage.probe(
      api,
      device: 'Web_Chrome',
      client: server(),
    );
    expect(s, isNotNull);
    expect(s!.description, contains('through the demo server'));
    expect(s.maxObjectBytes, 16);
    expect(
      await ServerDemoStorage.probe(
        api,
        device: 'Web_Chrome',
        client: server(infoStatus: 404),
      ),
      isNull,
    );
  });

  test(
    'a save PUTs <device>/<date>/<time>_<name>; it lists and opens back',
    () async {
      final ServerDemoStorage s = ServerDemoStorage(
        api: api,
        description: 'the server',
        device: 'Web_Chrome',
        maxObjectBytes: 16,
        client: server(),
        clock: () => DateTime.utc(2026, 12, 10, 7, 5, 9),
      );
      final String where = await s.saveSource(
        'my take.webm',
        MediaBytesSource(Uint8List.fromList([1, 2, 3])),
      );
      const String path = 'Web_Chrome/2026-12-10/070509_my_take.webm';
      expect(where, 'the server: $path');
      expect(
        asked.last,
        'PUT /v1/storage/file?path=${Uri.encodeQueryComponent(path)}',
      );
      expect(await s.listMedia(), [path]);
      final MediaSource opened = await s.open(path);
      expect((opened as MediaBytesSource).bytes, [1, 2, 3]);
      expect(opened.name, '070509_my_take.webm');
      await expectLater(
        s.open('Web_Chrome/none.wav'),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            'no file Web_Chrome/none.wav',
          ),
        ),
      );
    },
  );

  test(
    'a file larger than the server takes is refused before sending',
    () async {
      final ServerDemoStorage s = ServerDemoStorage(
        api: api,
        description: 'the server',
        device: 'd',
        maxObjectBytes: 16,
        client: server(),
      );
      await expectLater(
        s.save('big.wav', Uint8List(17)),
        throwsA(isA<StateError>()),
      );
      expect(asked, isEmpty);
    },
  );

  test('names become what the server takes', () {
    expect(ServerDemoStorage.safeName('a b/c?.srt'), 'a_b_c_.srt');
    expect(ServerDemoStorage.safeName('..hidden'), 'hidden');
  });
}
