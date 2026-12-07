/// The engine in the browser: sherpa-onnx's WebAssembly build in a Web
/// Worker, so its calls never block the page.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_web_plugins/flutter_web_plugins.dart';
import 'package:web/web.dart' as web;

import '../engine.dart';
import 'worker_source.dart';

/// Registered by Flutter in the browser.
final class TomMediaSherpaWeb {
  static void registerWith(Registrar registrar) {
    SherpaEngine.starter = startWorkerEngine;
  }
}

const String _assets = 'packages/sherpa_onnx_web/assets';

/// The wrappers the engine uses: speech recognition, voice activity, and
/// speaker separation (for `tom_media_analysis_sherpa`).
const List<String> _wrappers = [
  'sherpa-onnx-asr.js',
  'sherpa-onnx-vad.js',
  'sherpa-onnx-speaker-diarization.js',
];

/// Starts the engine in a Web Worker. The browser computes with one thread,
/// whatever [threads] asks.
Future<SherpaEngine> startWorkerEngine({int threads = 1}) async {
  Future<String> text(String name) async {
    final ByteData data = await rootBundle.load('$_assets/$name');
    return utf8.decode(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
  }

  final String glue = await text('sherpa-onnx-wasm-web.js');
  final List<String> wrappers = [
    for (final String name in _wrappers) await text(name),
  ];
  final ByteData wasm = await rootBundle.load(
    '$_assets/sherpa-onnx-wasm-web.wasm',
  );

  final String url = web.URL.createObjectURL(
    web.Blob(
      [sherpaWorkerSource.toJS].toJS,
      web.BlobPropertyBag(type: 'text/javascript'),
    ),
  );
  final web.Worker worker = web.Worker(url.toJS);
  final Map<int, Completer<Object?>> pending = {};
  bool stopped = false;

  void failAll(String why) {
    for (final Completer<Object?> c in pending.values) {
      c.completeError(SherpaBackendError(why));
    }
    pending.clear();
  }

  worker.onmessage = (web.MessageEvent event) {
    final JSObject m = event.data! as JSObject;
    final int id = (m.getProperty<JSNumber>('id'.toJS)).toDartInt;
    final Completer<Object?>? waiting = pending.remove(id);
    if (waiting == null) return;
    if (m.getProperty<JSBoolean>('ok'.toJS).toDart) {
      waiting.complete(m.getProperty<JSAny?>('result'.toJS).dartify());
    } else {
      waiting.completeError(
        SherpaBackendError(m.getProperty<JSString>('error'.toJS).toDart),
      );
    }
  }.toJS;
  worker.onerror = (web.Event event) {
    final String why = event is web.ErrorEvent
        ? event.message
        : 'the engine worker failed';
    failAll(why);
  }.toJS;

  int next = 0;
  Future<Object?> post(JSObject message, int id, [JSArray<JSObject>? move]) {
    final Completer<Object?> done = Completer<Object?>();
    pending[id] = done;
    if (move == null) {
      worker.postMessage(message);
    } else {
      worker.postMessage(message, move);
    }
    return done.future;
  }

  final Uint8List bytes = Uint8List.fromList(
    wasm.buffer.asUint8List(wasm.offsetInBytes, wasm.lengthInBytes),
  );
  final JSArrayBuffer wasmBuffer = bytes.buffer.toJS;
  final int initId = next++;
  final JSObject init = JSObject()
    ..['op'] = 'init'.toJS
    ..['id'] = initId.toJS
    ..['glue'] = glue.toJS
    ..['wrappers'] = [for (final String w in wrappers) w.toJS].toJS
    ..['wasm'] = wasmBuffer;
  try {
    await post(init, initId, [wasmBuffer as JSObject].toJS);
  } on Object {
    worker.terminate();
    web.URL.revokeObjectURL(url);
    rethrow;
  }

  return SherpaChannelEngine(
    runsIn: 'web worker',
    threads: 1,
    tagsSoundEvents: false,
    send: (String op, Map<String, Object?> args) {
      if (stopped) {
        return Future<Object?>.error(
          const SherpaBackendError('the engine is stopped'),
        );
      }
      final int id = next++;
      final JSObject message = JSObject()
        ..['op'] = op.toJS
        ..['id'] = id.toJS
        ..['args'] = _jsArgs(args);
      return post(message, id);
    },
    stop: () async {
      stopped = true;
      worker.terminate();
      web.URL.revokeObjectURL(url);
      failAll('the engine was disposed');
    },
  );
}

/// The request's arguments as JavaScript; samples as their own
/// `Float32Array` (a copy, never a view's whole buffer).
JSObject _jsArgs(Map<String, Object?> args) {
  final JSObject out = JSObject();
  for (final MapEntry<String, Object?> e in args.entries) {
    final Object? v = e.value;
    out[e.key] = switch (v) {
      final Float32List samples => Float32List.fromList(samples).toJS,
      final Map<Object?, Object?> map => map.jsify(),
      final String s => s.toJS,
      final num n => n.toJS,
      final bool b => b.toJS,
      null => null,
      _ => v.jsify(),
    };
  }
  return out;
}
