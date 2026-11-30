/// Waiting for a platform call with a time limit and a cancellation.
library;

import 'dart:async';

import 'package:tom_media_model/tom_media_model.dart';

/// [work]'s result, or null when [limit] passes or [cancel] is cancelled
/// first. The timer is cancelled as soon as one of them happens, so nothing
/// waits on after the answer.
Future<T?> within<T extends Object>(
  Future<T> work,
  Duration limit,
  TomCancellationToken cancel,
) {
  final Completer<T?> result = Completer<T?>();
  final Timer timer = Timer(limit, () {
    if (!result.isCompleted) result.complete(null);
  });
  void finish(T? value) {
    timer.cancel();
    if (!result.isCompleted) result.complete(value);
  }

  unawaited(
    work.then(
      finish,
      onError: (Object error, StackTrace stack) {
        timer.cancel();
        if (!result.isCompleted) result.completeError(error, stack);
      },
    ),
  );
  unawaited(cancel.whenCancelled.then((_) => finish(null)));
  return result.future;
}
