/// What the package is, read from its source: plain Dart, whose default
/// entry point and `testing.dart` any program links, the browser included;
/// `io.dart` alone reaches `dart:io`, `web.dart` alone the browser's API.
library;

import 'dart:io';

import 'package:test/test.dart';

void main() {
  const package = 'tom_media_model_store';
  const allowedDependencies = <String>{
    'archive',
    'crypto',
    'tom_media_model',
    'web',
  };
  const neutral = <String>{
    'dart:async',
    'dart:convert',
    'dart:typed_data',
    'package:archive/archive.dart',
    'package:crypto/crypto.dart',
    'package:tom_media_model/tom_media_model.dart',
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

  test('the default entry point and testing.dart reach only platform-neutral '
      'libraries, so a browser build links them', () {
    for (final entry in ['lib/$package.dart', 'lib/testing.dart']) {
      expect(outside(entry).difference(neutral), isEmpty, reason: entry);
    }
  });

  test('io.dart alone reaches dart:io, web.dart alone the browser', () {
    expect(outside('lib/io.dart').difference(neutral), {'dart:io'});
    expect(outside('lib/web.dart').difference(neutral), {
      'dart:js_interop',
      'dart:js_interop_unsafe',
      'package:web/web.dart',
    });
    final entries = sources.keys.where((p) => p.split('/').length == 2);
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
