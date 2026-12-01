/// Android's speech recognizer over a file, on the device.
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/foundation.dart' as foundation show TargetPlatform;
import 'package:flutter/services.dart';
import 'package:tom_media_transcribe/tom_media_transcribe.dart';

/// Transcripts with Android's `SpeechRecognizer` over a file (Android 13
/// and later), on the device only: refused unless the on-device recognizer
/// has the language's pack installed, and never the network service.
///
/// The recognizer reports text per utterance and no times, so the
/// transcript is one segment over the whole sound holding every utterance.
/// It is an option, not a default: most devices have no on-device pack for
/// most languages, and the emulator has none.
final class AndroidTranscriber implements MediaTranscriber {
  AndroidTranscriber({this.locale = 'en-US'});

  /// The locale recognized, e.g. `de-DE`.
  final String locale;

  static const MethodChannel _channel = MethodChannel(
    'tom_media_transcribe_android',
  );

  bool _disposed = false;
  Future<void> _turn = Future<void>.value();

  static bool get _onAndroid =>
      !kIsWeb && defaultTargetPlatform == foundation.TargetPlatform.android;

  @override
  TranscriberDescription get description => TranscriberDescription(
    engine: 'Android SpeechRecognizer ($locale)',
    inputFormat: PcmFormat.speech,
    languages: [locale],
    detectsLanguage: false,
    wordTimes: false,
    confidence: false,
    sendsAudio: false,
  );

  @override
  Future<MediaCapability> capabilities({
    TomCancellationToken cancel = TomCancellationToken.none,
  }) async {
    if (_disposed) {
      return const MediaCapability.unavailable(
        'The transcriber was disposed.',
        code: MediaErrorCode.unavailable,
      );
    }
    if (!_onAndroid) {
      return const MediaCapability.unavailable(
        "Android's speech recognizer exists on Android only.",
        code: MediaErrorCode.unavailable,
      );
    }
    final Map<Object?, Object?> answer = (await _channel
        .invokeMapMethod<Object?, Object?>('capabilities', {
          'locale': locale,
        }))!;
    if (answer['available'] == true) return const MediaCapability.available();
    return MediaCapability.unavailable(
      answer['reason']! as String,
      code: _code(answer['code'] as String?),
    );
  }

  @override
  Future<MediaTranscript> transcribe(
    Stream<AudioChunk> sound, {
    String? language,
    MediaProgressCallback? onProgress,
    TomCancellationToken cancel = TomCancellationToken.none,
  }) {
    final Future<MediaTranscript> run = _turn.then(
      (_) => _transcribe(sound, language, onProgress, cancel),
    );
    _turn = run.then((_) {}, onError: (Object _) {});
    return run;
  }

  Future<MediaTranscript> _transcribe(
    Stream<AudioChunk> sound,
    String? language,
    MediaProgressCallback? onProgress,
    TomCancellationToken cancel,
  ) async {
    if (_disposed) throw const MediaFailed('The transcriber was disposed.');
    if (!_onAndroid) {
      throw const MediaUnavailable(
        "Android's speech recognizer exists on Android only.",
      );
    }
    if (language != null && !description.understands(language)) {
      throw MediaUnsupported(
        'This transcriber recognizes $locale, not $language.',
        detail: 'make one with AndroidTranscriber(locale: ...)',
      );
    }
    final int id = (await _invoke<int>('begin', const {}))!;
    Duration read = Duration.zero;
    try {
      await for (final AudioChunk chunk in sound) {
        if (cancel.isCancelled) {
          throw TomOperationCancelled('transcript', cancel.reason);
        }
        if (chunk.format != PcmFormat.speech) {
          throw MediaUnsupported(
            "Android's recognizer is given 16 kHz mono sound.",
            detail:
                'got ${chunk.format.sampleRate} Hz, '
                '${chunk.format.channels} channels',
          );
        }
        await _invoke<void>('append', {
          'id': id,
          'samples': Float32List.fromList(chunk.samples),
        });
        read = chunk.end;
        onProgress?.call(MediaProgress(done: read, note: 'reading'));
      }
    } on Object {
      await _channel.invokeMethod<void>('abort', {'id': id});
      rethrow;
    }
    if (cancel.isCancelled) {
      await _channel.invokeMethod<void>('abort', {'id': id});
      throw TomOperationCancelled('transcript', cancel.reason);
    }
    final StreamSubscription<String> stop = cancel.whenCancelled
        .asStream()
        .listen((_) => _channel.invokeMethod<void>('abort', {'id': id}));
    final Map<Object?, Object?> answer;
    try {
      answer = (await _invoke<Map<Object?, Object?>>('finish', {
        'id': id,
        'locale': locale,
      }))!;
    } finally {
      await stop.cancel();
    }
    if (cancel.isCancelled) {
      throw TomOperationCancelled('transcript', cancel.reason);
    }
    onProgress?.call(MediaProgress(done: read, total: read, note: 'done'));
    return transcriptOf(
      answer['utterances']! as List<Object?>,
      read,
      engine: description.engine,
      language: locale,
    );
  }

  Future<T?> _invoke<T>(String method, Map<String, Object?> args) async {
    try {
      return await _channel.invokeMethod<T>(method, args);
    } on PlatformException catch (e) {
      throw MediaException.fromJson({
        'code': _code(e.code).name,
        'message': e.message ?? 'The recognition failed.',
        if (e.details != null) 'detail': '${e.details}',
      });
    }
  }

  static MediaErrorCode _code(String? code) => switch (code) {
    'permissionRefused' => MediaErrorCode.permissionRefused,
    'unsupported' => MediaErrorCode.unsupported,
    'unavailable' => MediaErrorCode.unavailable,
    _ => MediaErrorCode.failed,
  };

  @override
  Future<void> dispose() async {
    _disposed = true;
    await _turn;
  }
}

/// The transcript of [utterances] in sound of length [length]: one segment
/// over the whole sound (the recognizer reports no times), empty when
/// nothing was recognized.
MediaTranscript transcriptOf(
  List<Object?> utterances,
  Duration length, {
  required String engine,
  required String language,
}) {
  final String text = [
    for (final Object? u in utterances)
      if ('$u'.trim().isNotEmpty) '$u'.trim(),
  ].join(' ');
  return MediaTranscript(
    engine: engine,
    language: language,
    segments: [
      if (text.isNotEmpty)
        TranscriptSegment(start: Duration.zero, end: length, text: text),
    ],
  );
}
