/// What the package is, read from its source: its entry point reaches
/// nothing platform-specific beyond Flutter's channels, and it depends on
/// what the design allows alone.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  const package = 'tom_media_transcribe_sherpa';
  const allowedDependencies = <String>{
    'flutter',
    'tom_media_model',
    'tom_media_model_store',
    'tom_media_sherpa',
    'tom_media_transcribe',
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

  Set<String> outside(String entry) => {
    for (final path in closure(entry))
      for (final uri in importsOf(sources[path]!))
        if (uri.contains(':')) uri,
  };

  test('the entry point reaches dart:async, typed data and the allowed '
      'packages alone; no dart:io, no isolate, no JavaScript', () {
    for (final uri in outside('lib/$package.dart')) {
      final ok =
          const {'dart:async', 'dart:typed_data', 'dart:math'}.contains(uri) ||
          allowedDependencies.any((d) => uri.startsWith('package:$d/'));
      expect(ok, isTrue, reason: uri);
    }
    final reached = closure('lib/$package.dart');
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

  test('nothing in the library names an application', () {
    for (final entry in sources.entries) {
      expect(
        entry.value,
        isNot(contains(RegExp(r'webwork|\bforge\b', caseSensitive: false))),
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
