/// What the package is, read from its source: plain Dart any program can
/// link, the browser included, depending on what the design allows alone.
library;

import 'dart:io';

import 'package:test/test.dart';

void main() {
  const package = 'tom_media_model';
  const allowedDependencies = <String>{'tom_basics'};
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

  const neutral = {
    'dart:async',
    'dart:convert',
    'dart:math',
    'dart:typed_data',
  };

  void expectReaches(String entry, Set<String> platformLibraries) {
    for (final path in closure(entry)) {
      for (final uri in importsOf(sources[path]!)) {
        if (!uri.contains(':')) continue;
        final ok =
            neutral.contains(uri) ||
            platformLibraries.contains(uri) ||
            allowedDependencies.any((d) => uri.startsWith('package:$d/'));
        expect(ok, isTrue, reason: '$entry reaches $path, which imports $uri');
      }
    }
  }

  test('the default entry point reaches only platform-neutral libraries, '
      'so a browser build links it', () {
    expectReaches('lib/$package.dart', const {});
  });

  test('io.dart adds dart:io and nothing else', () {
    expectReaches('lib/io.dart', const {'dart:io'});
    expect(
      closure('lib/$package.dart'),
      isNot(contains('lib/src/file_reader.dart')),
    );
  });

  test('every library is reached from an entry point', () {
    final entries = sources.keys.where((p) => p.split('/').length == 2);
    expect(entries, unorderedEquals(['lib/$package.dart', 'lib/io.dart']));
    final reached = <String>{for (final e in entries) ...closure(e)};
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
    expect(pubspec, isNot(contains('flutter:')));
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
