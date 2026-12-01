/// The engine on macOS, Windows, Linux, iOS and Android: sherpa-onnx in an
/// isolate of its own, so its calls (seconds each) never block the UI.
library;

import 'dart:async';
import 'dart:isolate';

import '../engine.dart';
import 'backend.dart';

/// Registered by Flutter on the native platforms.
final class TomMediaSherpaIo {
  static void registerWith() {
    SherpaEngine.starter = startIsolateEngine;
  }
}

/// Starts the engine in an isolate: the bindings are loaded there, and
/// every model opened lives there. [library] is the folder holding
/// sherpa-onnx's native library where it is not part of the process (a
/// Dart program outside Flutter, a host test); a Flutter application has
/// it in the process.
Future<SherpaEngine> startIsolateEngine({
  int threads = 2,
  String? library,
}) async {
  final ReceivePort replies = ReceivePort();
  final ReceivePort errors = ReceivePort();
  final ReceivePort exits = ReceivePort();
  final Map<int, Completer<Object?>> pending = {};
  final Completer<SendPort> ready = Completer<SendPort>();
  final Completer<void> exited = Completer<void>();
  bool stopped = false;

  void failAll(String why) {
    for (final Completer<Object?> c in pending.values) {
      c.completeError(SherpaBackendError(why));
    }
    pending.clear();
  }

  replies.listen((Object? message) {
    if (message is SendPort) {
      ready.complete(message);
      return;
    }
    final Map<Object?, Object?> m = message! as Map<Object?, Object?>;
    final Completer<Object?>? waiting = pending.remove(m['id']);
    if (waiting == null) return;
    if (m['ok'] == true) {
      waiting.complete(m['result']);
    } else {
      waiting.completeError(SherpaBackendError('${m['error']}'));
    }
  });
  errors.listen((Object? error) {
    final String why = error is List ? '${error.first}' : '$error';
    if (!ready.isCompleted) ready.completeError(SherpaBackendError(why));
    failAll(why);
  });
  exits.listen((_) {
    if (!exited.isCompleted) exited.complete();
    const String why = 'the engine isolate ended';
    if (!ready.isCompleted) ready.completeError(const SherpaBackendError(why));
    failAll(why);
  });

  final Isolate isolate = await Isolate.spawn(
    sherpaIsolateMain,
    (replies: replies.sendPort, library: library),
    onError: errors.sendPort,
    onExit: exits.sendPort,
    debugName: 'tom_media_sherpa',
  );
  final SendPort requests;
  try {
    requests = await ready.future;
  } on Object {
    isolate.kill(priority: Isolate.immediate);
    replies.close();
    errors.close();
    exits.close();
    rethrow;
  }

  int next = 0;
  return SherpaChannelEngine(
    runsIn: 'isolate',
    threads: threads,
    send: (String op, Map<String, Object?> args) {
      if (stopped) {
        return Future<Object?>.error(
          const SherpaBackendError('the engine is stopped'),
        );
      }
      final int id = next++;
      final Completer<Object?> done = Completer<Object?>();
      pending[id] = done;
      requests.send({'id': id, 'op': op, 'args': args});
      return done.future;
    },
    stop: () async {
      stopped = true;
      requests.send({
        'id': -1,
        'op': 'stop',
        'args': const <String, Object?>{},
      });
      await exited.future.timeout(
        const Duration(seconds: 10),
        onTimeout: () => isolate.kill(priority: Isolate.immediate),
      );
      failAll('the engine was disposed');
      replies.close();
      errors.close();
      exits.close();
    },
  );
}
