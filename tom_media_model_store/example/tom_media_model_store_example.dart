// A model fetched into a folder, opened from there, listed with its licence
// and deleted. The catalogue entry is written here by hand; an engine
// package such as `tom_media_transcribe_sherpa` brings its own catalogue.
//
// Run with the URL of a file and its SHA-256:
//   dart run example/tom_media_model_store_example.dart <url> <sha256> <size>
import 'dart:async';
import 'dart:io';

import 'package:tom_media_model_store/io.dart';

Future<void> main(List<String> args) async {
  if (args.length != 3) {
    print('usage: <url> <sha256> <size>');
    return;
  }
  final Uri url = Uri.parse(args[0]);
  final String name = url.pathSegments.last;
  final MediaModel model = MediaModel(
    id: 'example',
    title: 'Example model',
    purpose: 'showing the store',
    baseUrl: url.resolve('.'),
    licence: 'MIT',
    licenceUrl: 'https://opensource.org/license/mit',
    attribution: 'The example file, by whoever published it.',
    downloads: [
      ModelDownload.file(name, size: int.parse(args[2]), sha256: args[1]),
    ],
  );

  final Directory folder = await Directory.systemTemp.createTemp('models');
  final MediaModelStore store = folderModelStore(folder.path);

  // Cancelled after a minute; progress as a percentage.
  final TomCancellationSource cancel = TomCancellationSource();
  final Timer timer = Timer(
    const Duration(minutes: 1),
    () => cancel.cancel('took too long'),
  );
  try {
    final LocalModel local = await store.fetch(
      model,
      cancel: cancel.token,
      onProgress: (ModelProgress p) =>
          stdout.write('\r${(p.fraction * 100).toStringAsFixed(0)} %'),
    );
    print('\n$name is at ${local.path(name)}');
  } on MediaException catch (e) {
    print('\nnot fetched: ${e.message} ${e.detail ?? ''}');
    return;
  } on TomOperationCancelled catch (e) {
    print('\ncancelled: ${e.reason}');
    return;
  } finally {
    timer.cancel();
  }

  for (final InstalledModel m in await store.list()) {
    print('${m.model.title}: ${m.bytes} bytes');
  }
  for (final ModelLicence l in await store.licences()) {
    print(l.toText());
  }
  await store.delete(model.id);
  await folder.delete(recursive: true);
}
