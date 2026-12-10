// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The model mirror: the catalogue's files, fetched once from where the
/// catalogue says, kept on disk only when their size and SHA-256 are the
/// catalogue's, and served to a browser with CORS headers (the sherpa-onnx
/// release files on GitHub carry none, so a web page cannot fetch them).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:shelf/shelf.dart';

import 'catalogue.dart';

/// A fetched file that is not what the catalogue says; nothing was kept.
final class MirrorVerificationException implements Exception {
  const MirrorVerificationException(this.name, this.message);

  final String name;
  final String message;

  @override
  String toString() => 'mirror: $name: $message';
}

/// The mirror over [catalogue], keeping its files in [cacheDirectory].
final class ModelMirror {
  ModelMirror({
    required this.catalogue,
    required this.cacheDirectory,
    http.Client? client,
  }) : _client = client ?? http.Client();

  final MirrorCatalogue catalogue;

  /// Where the verified files are kept, under their names.
  final Directory cacheDirectory;

  final http.Client _client;
  final Map<String, Future<File>> _fetching = {};

  /// How many files were fetched from upstream in this run (for the tests
  /// and the log).
  int get fetchCount => _fetchCount;
  int _fetchCount = 0;

  static const String _partial = '.part';

  File _fileOf(MirrorFile f) => File(p.join(cacheDirectory.path, f.name));

  /// The verified file [f], fetched first where it is not kept yet. Two
  /// calls at once are one fetch. Throws [MirrorVerificationException]
  /// when the fetched bytes are not the catalogue's (nothing is kept), an
  /// [HttpException] when upstream does not answer the file.
  Future<File> fileFor(MirrorFile f) async {
    final File kept = _fileOf(f);
    if (await kept.exists() && await kept.length() == f.size) return kept;
    final Future<File>? running = _fetching[f.name];
    if (running != null) return running;
    final Future<File> fetching = _fetch(f, kept);
    _fetching[f.name] = fetching;
    try {
      return await fetching;
    } finally {
      unawaited(_fetching.remove(f.name));
    }
  }

  Future<File> _fetch(MirrorFile f, File kept) async {
    await cacheDirectory.create(recursive: true);
    final File part = File('${kept.path}$_partial');
    _fetchCount++;
    final http.StreamedResponse response = await _client.send(
      http.Request('GET', f.url),
    );
    if (response.statusCode != HttpStatus.ok) {
      await response.stream.drain<void>();
      throw HttpException(
        'upstream answered ${response.statusCode} for ${f.name}',
        uri: f.url,
      );
    }
    final IOSink sink = part.openWrite();
    final _DigestSink digest = _DigestSink();
    final ByteConversionSink hashing = sha256.startChunkedConversion(digest);
    int length = 0;
    try {
      await for (final List<int> chunk in response.stream) {
        length += chunk.length;
        if (length > f.size) break;
        hashing.add(chunk);
        sink.add(chunk);
      }
    } finally {
      await sink.close();
    }
    hashing.close();
    if (length != f.size) {
      await part.delete();
      throw MirrorVerificationException(
        f.name,
        'fetched ${length > f.size ? 'more than ' : ''}$length bytes, '
        'the catalogue says ${f.size}',
      );
    }
    final String got = digest.value.toString();
    if (got != f.sha256) {
      await part.delete();
      throw MirrorVerificationException(
        f.name,
        'SHA-256 $got, the catalogue says ${f.sha256}',
      );
    }
    return part.rename(kept.path);
  }

  /// Fetches every file of the catalogue not kept yet, one after the other;
  /// [log] is told each outcome. A failure is logged and the next file
  /// fetched.
  Future<void> prefetch(void Function(String line) log) async {
    for (final MirrorFile f in catalogue.files.values) {
      try {
        final File file = await fileFor(f);
        log('mirror: ${f.name} ready (${file.lengthSync()} bytes)');
      } on Object catch (e) {
        log('mirror: ${f.name} not fetched: $e');
      }
    }
  }

  /// The CORS headers every mirror answer carries.
  static const Map<String, String> corsHeaders = {
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Methods': 'GET, HEAD, OPTIONS',
    'Access-Control-Allow-Headers': '*',
    'Access-Control-Max-Age': '86400',
  };

  /// The path prefix the mirror answers under.
  static const String prefix = 'models/';

  /// Answers `GET`, `HEAD` and `OPTIONS` of `/models/<name>`; 404 for any
  /// other path (so a [Cascade] goes on), 502 when the file cannot be
  /// fetched or is not the catalogue's.
  Future<Response> handle(Request request) async {
    final String path = request.url.path;
    if (!path.startsWith(prefix)) return Response.notFound(null);
    final MirrorFile? f = catalogue[path.substring(prefix.length)];
    if (f == null) {
      return Response.notFound('no such model file', headers: corsHeaders);
    }
    switch (request.method) {
      case 'OPTIONS':
        return Response(HttpStatus.noContent, headers: corsHeaders);
      case 'GET' || 'HEAD':
        break;
      default:
        return Response(HttpStatus.methodNotAllowed, headers: corsHeaders);
    }
    final File file;
    try {
      file = await fileFor(f);
    } on Object catch (e) {
      return Response(
        HttpStatus.badGateway,
        body: 'the model file could not be fetched: $e',
        headers: corsHeaders,
      );
    }
    return Response.ok(
      request.method == 'HEAD' ? null : file.openRead(),
      headers: {
        ...corsHeaders,
        HttpHeaders.contentTypeHeader: 'application/octet-stream',
        HttpHeaders.contentLengthHeader: '${f.size}',
        // The name fixes the content: a new model is a new name.
        HttpHeaders.cacheControlHeader: 'public, max-age=31536000, immutable',
      },
    );
  }

  void close() => _client.close();
}

final class _DigestSink implements Sink<Digest> {
  late Digest value;

  @override
  void add(Digest data) => value = data;

  @override
  void close() {}
}
