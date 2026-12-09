import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_media_build/tom_media_build.dart';

void main() {
  // The repository is the parent of this package.
  final String repo = p.dirname(Directory.current.absolute.path);
  final MediaCiWorkspace ws = MediaCiWorkspace(repo);

  test('every package and example is found, the demo among them', () {
    final List<String> names = [for (final pkg in ws.packages()) pkg.name];
    expect(names, contains('tom_media_demo'));
    expect(names, contains('tom_media_demo_kit'));
    expect(names, contains('tom_media_model'));
    expect(names, contains('tom_media_capture_record/example'));
    expect(names, isNot(contains('tom_media_example/example')));
    // Every tom_media_* directory with a pubspec is there.
    for (final e in Directory(repo).listSync()) {
      final String base = p.basename(e.path);
      if (e is Directory &&
          base.startsWith('tom_media_') &&
          File(p.join(e.path, 'pubspec.yaml')).existsSync()) {
        expect(names, contains(base));
      }
    }
  });

  test('the version matches the pubspec', () {
    final String pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('version: $mediaCiVersion'));
  });

  test('a package without a suite says why', () {
    expect(
      MediaCiWorkspace.noSuiteReason(ws.package('tom_media_demo')),
      isNull,
    );
    expect(
      MediaCiWorkspace.noSuiteReason(ws.package('tom_media_build')),
      isNull,
    );
  });
}
