/// The store over memory: fetching, checking, archives, listing, licences.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:test/test.dart';
import 'package:tom_media_model_store/testing.dart';

final Uri base = Uri.parse('https://models.example/release/');

String hashOf(List<int> bytes) => '${sha256.convert(bytes)}';

Uint8List bytesOf(int length, int seed) => Uint8List.fromList([
  for (int i = 0; i < length; i++) (i * 31 + seed) & 255,
]);

/// A `.tar.bz2` holding [files] by name.
Uint8List tarBz2(Map<String, List<int>> files) {
  final Archive archive = Archive();
  for (final MapEntry<String, List<int>> f in files.entries) {
    archive.addFile(ArchiveFile.bytes(f.key, f.value));
  }
  return BZip2Encoder().encodeBytes(TarEncoder().encodeBytes(archive));
}

void main() {
  final Uint8List single = bytesOf(20000, 1);
  final Uint8List encoder = bytesOf(30000, 2);
  final Uint8List tokens = utf8.encode('a 1\nb 2\n');
  final Uint8List unwanted = bytesOf(50000, 3);
  final Uint8List archive = tarBz2({
    'model-x/encoder.int8.onnx': encoder,
    'model-x/encoder.onnx': unwanted,
    'model-x/tokens.txt': tokens,
  });

  MediaModel modelWith({String? attribution, String singleSha = ''}) =>
      MediaModel(
        id: 'model-x',
        title: 'Model X',
        purpose: 'testing',
        baseUrl: base,
        licence: 'CC-BY-4.0',
        licenceUrl: 'https://creativecommons.org/licenses/by/4.0/',
        attribution: attribution,
        downloads: [
          ModelDownload.file(
            'vad.onnx',
            size: single.length,
            sha256: singleSha.isEmpty ? hashOf(single) : singleSha,
          ),
          ModelDownload.archive(
            'model-x.tar.bz2',
            size: archive.length,
            sha256: hashOf(archive),
            files: [
              ModelFile(
                'encoder.int8.onnx',
                size: encoder.length,
                sha256: hashOf(encoder),
                member: 'model-x/encoder.int8.onnx',
              ),
              ModelFile(
                'tokens.txt',
                size: tokens.length,
                sha256: hashOf(tokens),
                member: 'model-x/tokens.txt',
              ),
            ],
          ),
        ],
      );

  late MemoryModelStorage storage;
  late MemoryModelDownloader downloader;
  late MediaModelStore store;

  setUp(() {
    storage = MemoryModelStorage();
    downloader = MemoryModelDownloader({
      base.resolve('vad.onnx'): single,
      base.resolve('model-x.tar.bz2'): archive,
    });
    store = MediaModelStore(storage, downloader);
  });

  test('a model is fetched: each file checked, the archive\'s other members '
      'never written, progress up to the whole', () async {
    final MediaModel model = modelWith();
    final List<ModelProgress> progress = [];
    final LocalModel local = await store.fetch(model, onProgress: progress.add);
    expect(storage.files['model-x/vad.onnx'], single);
    expect(storage.files['model-x/encoder.int8.onnx'], encoder);
    expect(storage.files['model-x/tokens.txt'], tokens);
    expect(
      storage.files.keys.where((k) => k.contains('encoder.onnx')),
      isEmpty,
    );
    expect(storage.files.keys.where((k) => k.endsWith('.part')), isEmpty);
    expect(storage.files.containsKey('model-x/model.json'), isTrue);
    expect(local.path('tokens.txt'), 'memory:model-x/tokens.txt');
    expect(progress.last.fraction, 1.0);
    expect(
      progress.map((p) => p.received),
      orderedEquals([...progress.map((p) => p.received)]..sort()),
    );
  });

  test('a fetched model is found, and not downloaded again', () async {
    final MediaModel model = modelWith();
    expect(await store.find(model), isNull);
    await store.fetch(model);
    final int asked = downloader.requests.length;
    expect(await store.find(model), isNotNull);
    await store.fetch(model);
    expect(downloader.requests, hasLength(asked));
  });

  test('fetching one model twice at once is one fetch', () async {
    final MediaModel model = modelWith();
    final List<LocalModel> both = await Future.wait([
      store.fetch(model),
      store.fetch(model),
    ]);
    expect(both[0].model.id, both[1].model.id);
    expect(downloader.requests, hasLength(2));
  });

  test('a file whose SHA-256 is not the catalogue\'s is never kept', () async {
    final MediaModel model = modelWith(singleSha: '0' * 64);
    await expectLater(store.fetch(model), throwsA(isA<MediaFailed>()));
    expect(storage.files, isEmpty);
    expect(await store.find(model), isNull);
  });

  test(
    'an archive member that is not the catalogue\'s fails the fetch',
    () async {
      downloader.files[base.resolve('model-x.tar.bz2')] = tarBz2({
        'model-x/encoder.int8.onnx': bytesOf(30000, 9),
        'model-x/tokens.txt': tokens,
      });
      final MediaModel model = modelWith();
      await expectLater(store.fetch(model), throwsA(isA<MediaFailed>()));
      expect(storage.files.keys.where((k) => k.contains('encoder')), isEmpty);
    },
  );

  test('a request that fails is asked again; a missing file is not', () async {
    downloader.failing = 2;
    final MediaModel model = modelWith();
    await store.fetch(model);
    expect(
      downloader.requests.where((u) => u.path.endsWith('vad.onnx')),
      hasLength(3),
    );

    final MediaModelStore elsewhere = MediaModelStore(
      MemoryModelStorage(),
      MemoryModelDownloader({}),
    );
    await expectLater(elsewhere.fetch(model), throwsA(isA<MediaFailed>()));
    expect(
      (elsewhere.downloader as MemoryModelDownloader).requests,
      hasLength(1),
    );
    downloader.failing = 3;
    await expectLater(
      MediaModelStore(MemoryModelStorage(), downloader).fetch(model),
      throwsA(isA<MediaFailed>()),
    );
  });

  test('a download that breaks off is fetched again; one that keeps breaking '
      'off fails, leaving no partial file', () async {
    final MemoryModelDownloader breaking = MemoryModelDownloader(
      downloader.files,
      chunk: 512,
    )..breakingOff = 2;
    final MediaModel model = modelWith();
    await MediaModelStore(storage, breaking).fetch(model);
    expect(storage.files['model-x/vad.onnx'], single);
    expect(storage.files['model-x/encoder.int8.onnx'], encoder);
    expect(
      breaking.requests.where((u) => u.path.endsWith('vad.onnx')),
      hasLength(3),
    );

    // The archive breaking off: its files are fetched again.
    storage.files
      ..remove('model-x/model.json')
      ..remove('model-x/encoder.int8.onnx');
    breaking
      ..requests.clear()
      ..breakingOff = 1;
    await MediaModelStore(storage, breaking).fetch(model);
    expect(storage.files['model-x/encoder.int8.onnx'], encoder);
    expect(breaking.requests, [
      base.resolve('model-x.tar.bz2'),
      base.resolve('model-x.tar.bz2'),
    ]);

    final MemoryModelStorage empty = MemoryModelStorage();
    breaking.breakingOff = 3;
    await expectLater(
      MediaModelStore(empty, breaking).fetch(model),
      throwsA(
        isA<MediaFailed>().having(
          (MediaFailed e) => e.message,
          'message',
          'The download of Model X broke off.',
        ),
      ),
    );
    expect(empty.files.keys.where((k) => k.endsWith('.part')), isEmpty);
    expect(await MediaModelStore(empty, breaking).find(model), isNull);
  });

  test('cancelling stops the download and leaves no partial file', () async {
    final TomCancellationSource cancel = TomCancellationSource();
    final MediaModel model = modelWith();
    final Future<LocalModel> fetching = store.fetch(
      model,
      cancel: cancel.token,
      onProgress: (ModelProgress p) {
        if (p.received > 8000) cancel.cancel('enough');
      },
    );
    await expectLater(fetching, throwsA(isA<TomOperationCancelled>()));
    expect(storage.files.keys.where((k) => k.endsWith('.part')), isEmpty);
    expect(await store.find(model), isNull);
  });

  test('an application\'s base URL replaces the catalogue\'s', () async {
    final Uri mirror = Uri.parse('https://mirror.example/m');
    downloader.files
      ..[mirror.resolve('m/vad.onnx')] = single
      ..[mirror.resolve('m/model-x.tar.bz2')] = archive;
    store = MediaModelStore(storage, downloader, baseUrl: mirror);
    await store.fetch(modelWith());
    expect(
      downloader.requests.every((u) => u.host == 'mirror.example'),
      isTrue,
    );
  });

  test('models are listed, deleted, and their licences given', () async {
    await store.fetch(modelWith(attribution: 'Model X by Someone, CC-BY-4.0.'));
    final List<InstalledModel> listed = await store.list();
    expect(listed.single.model.id, 'model-x');
    expect(listed.single.bytes, single.length + encoder.length + tokens.length);
    final ModelLicence licence = (await store.licences()).single;
    expect(licence.licence, 'CC-BY-4.0');
    expect(licence.toText(), contains('Model X by Someone'));
    await store.delete('model-x');
    expect(await store.list(), isEmpty);
    expect(storage.files, isEmpty);
  });

  test('a model is opened by its path', () {
    final LocalModel local = LocalModel.folder(modelWith(), '/models/x');
    expect(local.path('tokens.txt'), '/models/x/tokens.txt');
    expect(() => local.path('nothing'), throwsStateError);
  });

  test('a model description round-trips through JSON', () {
    final MediaModel model = modelWith(attribution: 'A');
    final MediaModel back = MediaModel.fromJson(
      (jsonDecode(jsonEncode(model.toJson())) as Map).cast(),
    );
    expect(jsonEncode(back.toJson()), jsonEncode(model.toJson()));
    expect(back.files.map((f) => f.member), [
      null,
      'model-x/encoder.int8.onnx',
      'model-x/tokens.txt',
    ]);
  });
}
