/// Apple's Speech framework, on the device.
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/foundation.dart' as foundation show TargetPlatform;
import 'package:flutter/services.dart';
import 'package:tom_media_transcribe/tom_media_transcribe.dart';

/// Transcripts with Apple's Speech framework on macOS and iOS, on the device
/// only: a locale whose recognizer does not run on the device is refused,
/// and nothing is sent to Apple's servers.
///
/// The sound is written to a temporary file the recognizer reads (it takes
/// no stream of samples); the file is deleted when the transcript is done.
/// The recognizer finishes one result per utterance, and every one is kept:
/// a segment per utterance, with its words, their times and confidence.
///
/// Needs the Speech Recognition permission, asked for on the first
/// transcript (the application's `Info.plist` gives the reason in
/// `NSSpeechRecognitionUsageDescription`); on macOS also Dictation switched
/// on in System Settings, and the application started as an application
/// (from the Finder or `open`), since macOS shows the permission dialog to
/// no other.
final class AppleTranscriber implements MediaTranscriber {
  AppleTranscriber({this.locale = 'en-US'});

  /// The locale recognized, e.g. `de-DE`.
  final String locale;

  static const MethodChannel _channel = MethodChannel(
    'tom_media_transcribe_apple',
  );

  bool _disposed = false;
  Future<void> _turn = Future<void>.value();

  static bool get _onApple =>
      !kIsWeb &&
      (defaultTargetPlatform == foundation.TargetPlatform.macOS ||
          defaultTargetPlatform == foundation.TargetPlatform.iOS);

  @override
  TranscriberDescription get description => TranscriberDescription(
    engine: 'Apple Speech ($locale)',
    inputFormat: PcmFormat.speech,
    languages: [locale],
    detectsLanguage: false,
    wordTimes: true,
    confidence: true,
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
    if (!_onApple) {
      return const MediaCapability.unavailable(
        "Apple's speech recognizer exists on macOS and iOS only.",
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
    if (!_onApple) {
      throw const MediaUnavailable(
        "Apple's speech recognizer exists on macOS and iOS only.",
      );
    }
    if (language != null && !description.understands(language)) {
      throw MediaUnsupported(
        'This transcriber recognizes $locale, not $language.',
        detail: 'make one with AppleTranscriber(locale: ...)',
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
            "Apple's recognizer is given 16 kHz mono sound.",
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
    onProgress?.call(
      MediaProgress(done: Duration.zero, total: read, note: 'recognizing'),
    );
    final StreamSubscription<String> stop = cancel.whenCancelled
        .asStream()
        .listen((_) => _channel.invokeMethod<void>('abort', {'id': id}));
    final Map<Object?, Object?> answer;
    try {
      answer = (await _invoke<Map<Object?, Object?>>('finish', {
        'id': id,
        'locale': locale,
      }))!;
    } on TomOperationCancelled {
      throw TomOperationCancelled('transcript', cancel.reason);
    } finally {
      await stop.cancel();
    }
    onProgress?.call(MediaProgress(done: read, total: read, note: 'done'));
    return MediaTranscript(
      engine: description.engine,
      language: locale,
      segments: [
        for (final Object? u in answer['utterances']! as List<Object?>)
          ?segmentOf(u! as Map<Object?, Object?>),
      ],
    );
  }

  Future<T?> _invoke<T>(String method, Map<String, Object?> args) async {
    try {
      return await _channel.invokeMethod<T>(method, args);
    } on PlatformException catch (e) {
      if (e.code == 'cancelled') {
        throw const TomOperationCancelled('transcript');
      }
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

/// A segment from one utterance: its text, and its time from its first
/// word's start to its last word's end. Null for an utterance with no
/// words.
TranscriptSegment? segmentOf(Map<Object?, Object?> utterance) {
  Duration at(Object? seconds) =>
      Duration(microseconds: ((seconds! as num) * 1e6).round());
  final List<TranscriptWord> words = [
    for (final Object? item in utterance['words']! as List<Object?>)
      if (item case final Map<Object?, Object?> w)
        TranscriptWord(
          text: w['text']! as String,
          start: at(w['start']),
          end: at(w['end']),
          confidence: (w['confidence'] as num?)?.toDouble(),
        ),
  ];
  final String text = (utterance['text']! as String).trim();
  if (words.isEmpty || text.isEmpty) return null;
  final List<double> scores = [
    for (final TranscriptWord w in words)
      if (w.confidence != null) w.confidence!,
  ];
  return TranscriptSegment(
    start: words.first.start,
    end: words.last.end ?? words.last.start,
    text: text,
    words: words,
    confidence: scores.isEmpty
        ? null
        : scores.reduce((double a, double b) => a + b) / scores.length,
  );
}
