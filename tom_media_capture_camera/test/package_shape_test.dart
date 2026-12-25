/// What the package is, read from its source and its resolved dependencies:
/// what each entry point may reach, what it depends on, and what it never
/// brings into an application.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  const package = 'tom_media_capture_camera';
  const allowedDependencies = <String>{
    'camera',
    'camera_desktop',
    'flutter',
    'material_ui',
    'tom_media_capture',
    'tom_media_model',
    'web',
  };

  /// Each entry point, with the platform libraries it may reach beyond the
  /// ones every platform has.
  const entries = <String, Set<String>>{
    'lib/tom_media_capture_camera.dart': {},
    'lib/testing.dart': {},
    'lib/io.dart': {'dart:io'},
    'lib/web.dart': {'package:web'},
  };

  /// Packages this one must never bring into an application.
  const forbidden = <String>{
    // Recording sound alone is the other package's.
    'record',
    // Registers for Windows like camera_desktop; pub refuses the pair.
    'camera_windows',
  };

  final sources = {
    for (final f in Directory(
      'lib',
    ).listSync(recursive: true).whereType<File>())
      if (f.path.endsWith('.dart'))
        f.path.replaceAll(r'\', '/'): f.readAsStringSync(),
  };

  Iterable<String> importsOf(String source) => RegExp(
    r"^(?:import|export) '([^']+)'",
    multiLine: true,
  ).allMatches(source).map((m) => m.group(1)!);

  /// Every library an entry point reaches inside the package.
  Set<String> closure(String root) {
    final seen = <String>{};
    final pending = [root];
    while (pending.isNotEmpty) {
      final path = pending.removeLast();
      if (!seen.add(path)) continue;
      for (final uri in importsOf(sources[path]!)) {
        if (uri.contains(':')) continue;
        final parts = [...path.split('/')..removeLast(), ...uri.split('/')];
        final normal = <String>[];
        for (final part in parts) {
          if (part == '..') {
            normal.removeLast();
          } else if (part != '.') {
            normal.add(part);
          }
        }
        pending.add(normal.join('/'));
      }
    }
    return seen;
  }

  test('each entry point reaches only the platform libraries it is for', () {
    for (final entry in entries.entries) {
      for (final path in closure(entry.key)) {
        for (final uri in importsOf(sources[path]!)) {
          final ok =
              !uri.contains(':') ||
              !(uri.startsWith('dart:io') ||
                  uri.startsWith('dart:js_interop') ||
                  uri.startsWith('package:web/')) ||
              entry.value.contains(uri.split('/').first);
          expect(
            ok,
            isTrue,
            reason: '${entry.key} reaches $path, which imports $uri',
          );
        }
      }
    }
  });

  test('every library is reached from an entry point', () {
    final roots = sources.keys.where((p) => p.split('/').length == 2);
    expect(roots, unorderedEquals(entries.keys));
    expect(entries.keys, contains('lib/$package.dart'));
    final reached = <String>{for (final e in roots) ...closure(e)};
    expect(reached, hasLength(sources.length), reason: 'no orphan library');
  });

  test('the pubspec depends on what the design allows alone', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final dependencies = pubspec
        .split('\ndev_dependencies:')
        .first
        .split('\ndependencies:')
        .last;
    final names = RegExp(
      r'^  (\w+):',
      multiLine: true,
    ).allMatches(dependencies).map((m) => m.group(1)).toSet();
    expect(names, allowedDependencies);
  });

  test('the resolved dependencies bring nothing forbidden', () {
    final config =
        jsonDecode(File('.dart_tool/package_config.json').readAsStringSync())
            as Map<String, Object?>;
    final resolved = {
      for (final p in config['packages']! as List<Object?>)
        (p! as Map<String, Object?>)['name']! as String,
    };
    expect(resolved.intersection(forbidden), isEmpty);
  });

  test('nothing in the library names an application', () {
    for (final entry in sources.entries) {
      expect(
        entry.value,
        isNot(contains(RegExp('webwork|forge', caseSensitive: false))),
        reason: entry.key,
      );
    }
  });

  test('the licence is the BSD 3-Clause text', () {
    expect(
      File('LICENSE').readAsStringSync(),
      startsWith('BSD 3-Clause License'),
    );
  });
}
