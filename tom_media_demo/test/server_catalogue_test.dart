// The model mirror of the demo's server (`tom_media_demo_server`) serves the
// files its `models.json` lists. This test writes that list from the
// catalogues themselves (`UPDATE_SERVER_CATALOGUE=true`) and fails while the
// two differ, so a model added to a catalogue is not missing in a browser.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_media_analysis_sherpa/tom_media_analysis_sherpa.dart'
    show SherpaAnalysisModels;
import 'package:tom_media_model_store/tom_media_model_store.dart';
import 'package:tom_media_transcribe_sherpa/tom_media_transcribe_sherpa.dart';

/// Every file a browser fetches through the mirror, by name.
List<Map<String, Object?>> mirrorFiles() {
  final Map<String, Map<String, Object?>> byName = {};
  for (final MediaModel m in [
    sileroVad,
    ...SherpaSpeechModels.all,
    ...SherpaAnalysisModels.all,
  ]) {
    for (final ModelDownload d in m.downloads) {
      byName[d.name] = {
        'name': d.name,
        'url': '${m.baseUrl.resolve(d.name)}',
        'size': d.size,
        'sha256': d.sha256,
      };
    }
  }
  return [
    for (final String name in byName.keys.toList()..sort()) byName[name]!,
  ];
}

void main() {
  test("the server's models.json lists every catalogue download", () {
    final File file = File('../tom_media_demo_server/models.json');
    final String want =
        '${const JsonEncoder.withIndent('  ').convert(mirrorFiles())}\n';
    if (Platform.environment['UPDATE_SERVER_CATALOGUE'] == 'true') {
      file.writeAsStringSync(want);
    }
    expect(
      file.readAsStringSync(),
      want,
      reason:
          'run UPDATE_SERVER_CATALOGUE=true flutter test '
          'test/server_catalogue_test.dart',
    );
  });
}
