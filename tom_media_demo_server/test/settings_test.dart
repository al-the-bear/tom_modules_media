// The configuration: server.example.yaml read as the container reads it,
// and the settings refused when they cannot be read.
@TestOn('vm')
library;

import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_media_demo_server/tom_media_demo_server.dart';

import '../bin/tom_media_demo_server.reflection.dart';

void main() {
  test('server.example.yaml configures HTTPS on the VPN address', () {
    initializeReflection();
    mediaDemoInitialize(configFile: 'server.example.yaml');
    final MediaDemoServerConfiguration c = MediaDemoServerConfiguration([]);
    expect(c.host, '10.8.0.1');
    expect(c.port, 47920);
    expect(c.noSsl, isFalse);
    expect(c.settings.repository, 'al-the-bear/tom_tsm_demo_vault');
    expect(c.settings.folder, 'tom_media_demo');
    expect(c.settings.webRoot, '/web');
    expect(c.settings.cacheDirectory, '/data/models');
    expect(c.settings.catalogue, '/app/models.json');
    expect(c.settings.tokenFile, '/config/github_token');
    expect(c.settings.prefetch, isTrue);
    expect(mediaDemoHealthUrl(c).toString(), 'https://10.8.0.1:47920/health');
  });

  test('a repository that is not owner/name is refused', () {
    expect(
      () => MediaDemoSettings.fromMap({'repository': 'no-slash'}),
      throwsA(isA<MediaDemoSettingsException>()),
    );
    expect(
      () => MediaDemoSettings.fromMap({'prefetch': 'maybe'}),
      throwsA(isA<MediaDemoSettingsException>()),
    );
  });

  test('the token comes from the file, else GITHUB_TOKEN, never empty', () {
    final Directory temp = Directory.systemTemp.createTempSync('token');
    addTearDown(() => temp.deleteSync(recursive: true));
    final File f = File('${temp.path}/t')..writeAsStringSync('  abc \n');
    expect(MediaDemoSettings(tokenFile: f.path).token(), 'abc');
    expect(
      const MediaDemoSettings().token({'GITHUB_TOKEN': 'from-env'}),
      'from-env',
    );
    expect(const MediaDemoSettings().token({}), isNull);
    expect(
      () => MediaDemoSettings(tokenFile: '${temp.path}/none').token(),
      throwsA(isA<MediaDemoSettingsException>()),
    );
  });
}
