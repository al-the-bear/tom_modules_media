/// What the package is, read from its source: a Dart-only plugin whose
/// default entry point and `testing.dart` reach nothing platform-specific;
/// the isolate half (registered on the native platforms) alone reaches
/// sherpa-onnx's bindings, the worker half (registered in the browser)
/// alone the browser's API.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  const package = 'tom_media_sherpa';
  const allowedDependencies = <String>{
    'flutter',
    'flutter_web_plugins',
    'sherpa_onnx',
    'tom_media_model',
    'tom_media_model_store',
    'web',
  };
  const neutral = <String>{
    'dart:async',
    'dart:convert',
    'dart:math',
    'dart:typed_data',
    'package:tom_media_model/tom_media_model.dart',
    'package:tom_media_model_store/tom_media_model_store.dart',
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

  test('the isolate half alone reaches the bindings, the worker half alone '
      'the browser; each is registered by Flutter, not imported', () {
    expect(outside('lib/src/io/io_plugin.dart').difference(neutral), {
      'dart:isolate',
      'package:sherpa_onnx/sherpa_onnx.dart',
    });
    expect(outside('lib/src/web/web_plugin.dart').difference(neutral), {
      'dart:js_interop',
      'dart:js_interop_unsafe',
      'package:flutter/services.dart',
      'package:flutter_web_plugins/flutter_web_plugins.dart',
      'package:web/web.dart',
    });
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(
      RegExp('dartFileName: src/io/io_plugin.dart').allMatches(pubspec),
      hasLength(5),
    );
    expect(pubspec, contains('fileName: src/web/web_plugin.dart'));
    final entries = [
      ...sources.keys.where((p) => p.split('/').length == 2),
      'lib/src/io/io_plugin.dart',
      'lib/src/web/web_plugin.dart',
    ];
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
