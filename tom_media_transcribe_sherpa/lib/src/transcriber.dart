/// Transcripts with Whisper and Parakeet over sherpa-onnx.
library;

import 'dart:async';

import 'package:tom_media_sherpa/tom_media_sherpa.dart';
import 'package:tom_media_transcribe/tom_media_transcribe.dart';

import 'catalogue.dart';

/// A transcriber over a speech model of [SherpaSpeechModels], on the
/// device: no sound leaves it.
///
/// Long sound is cut by Silero VAD into stretches of speech of at most
/// 25 s, the level evened before detection, each stretch widened by 0.25 s
/// on both sides and recognized on its own; segments are the stretches.
/// Whisper's labels for stretches without words (`(static)`,
/// `[BLANK_AUDIO]`, `(music)`) are dropped. Every call runs off the
/// calling thread: in an isolate, or in a Web Worker in the browser.
final class SherpaTranscriber implements MediaTranscriber {
  /// A transcriber over [model] (fetched with the model store from
  /// [SherpaSpeechModels]) and Silero VAD's [vad] (`sileroVad` of
  /// `tom_media_sherpa`). Nothing is loaded until [capabilities] or
  /// [transcribe] is called; [open] loads at once.
  SherpaTranscriber(this.model, {required this.vad, SherpaEngine? engine})
    : _recognizerModel = SherpaSpeechModels.recognizerOf(model),
      _engine = engine;

  /// A transcriber with its model loaded. Throws [MediaUnavailable] where
  /// the engine cannot run, [MediaFailed] where the model does not load.
  static Future<SherpaTranscriber> open(
    LocalModel model, {
    required LocalModel vad,
    SherpaEngine? engine,
  }) async {
    final SherpaTranscriber transcriber = SherpaTranscriber(
      model,
      vad: vad,
      engine: engine,
    );
    await transcriber._load();
    return transcriber;
  }

  final LocalModel model;
  final LocalModel vad;
  final SherpaRecognizerModel? _recognizerModel;
  SherpaEngine? _engine;
  Future<SherpaRecognizer>? _recognizer;
  Future<void> _turn = Future<void>.value();
  bool _disposed = false;

  bool get _isWhisper => _recognizerModel?.kind == SherpaModelKind.whisper;

  @override
  TranscriberDescription get description => TranscriberDescription(
    engine: 'sherpa-onnx ${_recognizerModel?.name ?? model.model.id}',
    inputFormat: sherpaFormat,
    languages: _isWhisper ? null : SherpaSpeechModels.parakeetLanguages,
    detectsLanguage: _isWhisper,
    // sherpa-onnx's Whisper exports lack the attention outputs word times
    // need; Parakeet gives the start of each word.
    wordTimes: !_isWhisper,
    confidence: false,
    sendsAudio: false,
  );

  Future<SherpaRecognizer> _load() {
    final Future<SherpaRecognizer>? loading = _recognizer;
    if (loading != null) return loading;
    final SherpaRecognizerModel? recognizerModel = _recognizerModel;
    if (recognizerModel == null) {
      return Future<SherpaRecognizer>.error(
        MediaUnsupported(
          '${model.model.title} is not a speech model.',
          detail: 'not in SherpaSpeechModels: ${model.model.id}',
        ),
      );
    }
    final Future<SherpaRecognizer> started = () async {
      final SherpaEngine engine = _engine ??= await SherpaEngine.start();
      return engine.openRecognizer(recognizerModel);
    }();
    _recognizer = started;
    started.ignore();
    return started.catchError((Object error) {
      _recognizer = null;
      throw error;
    });
  }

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
    try {
      await _load();
      return const MediaCapability.available();
    } on MediaException catch (e) {
      return MediaCapability.unavailable(
        [e.message, ?e.detail].join(' '),
        code: e.code,
      );
    }
  }

  @override
  Future<MediaTranscript> transcribe(
    Stream<AudioChunk> sound, {
    String? language,
    MediaProgressCallback? onProgress,
    TomCancellationToken cancel = TomCancellationToken.none,
  }) {
    // One transcript at a time: the engine serves one call after another,
    // and Whisper's language is a setting of the loaded model.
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
    if (_disposed) {
      throw const MediaFailed('The transcriber was disposed.');
    }
    if (language != null && !description.understands(language)) {
      throw MediaUnsupported(
        '${_recognizerModel?.name} does not transcribe $language.',
        detail: 'it transcribes ${description.languages?.join(', ')}',
      );
    }
    final SherpaRecognizer recognizer = await _load();
    final SherpaEngine engine = _engine!;
    final String code = language == null
        ? ''
        : language.split(RegExp('[-_]')).first.toLowerCase();
    await recognizer.setLanguage(_isWhisper ? code : '');
    final SpeechStretcher stretcher = await openSpeechStretcher(engine, vad);
    final List<TranscriptSegment> segments = [];
    String? found;
    Duration read = Duration.zero;
    try {
      await for (final SpeechStretch stretch in stretcher.stretches(
        sound,
        cancel: cancel,
        onProgress: (Duration d) {
          read = d;
        },
      )) {
        if (cancel.isCancelled) {
          throw TomOperationCancelled('transcript', cancel.reason);
        }
        final SherpaRecognition r = await recognizer.recognize(stretch.samples);
        if (r.language.isNotEmpty) found ??= r.language;
        if (!isNoiseLabel(r.text)) {
          segments.add(
            TranscriptSegment(
              start: stretch.start,
              end: stretch.end,
              text: r.text,
              words: wordsOf(r.tokens, r.times, stretch.start),
            ),
          );
        }
        onProgress?.call(
          MediaProgress(done: read, note: '${segments.length} segments'),
        );
      }
    } finally {
      await stretcher.detector.close();
    }
    onProgress?.call(
      MediaProgress(
        done: read,
        total: read,
        note: '${segments.length} segments',
      ),
    );
    return MediaTranscript(
      engine: description.engine,
      language: _isWhisper ? (code.isEmpty ? found : code) : language,
      segments: segments,
    );
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await _turn;
    final Future<SherpaRecognizer>? loading = _recognizer;
    if (loading != null) {
      try {
        await (await loading).close();
      } on Object {
        // Not loaded: nothing to free.
      }
    }
  }
}

/// Whisper writes what it hears in a stretch without words as a label:
/// `(static)`, `[BLANK_AUDIO]`, `(music)`. Such a segment is dropped.
bool isNoiseLabel(String text) {
  final String t = text.trim();
  return t.isEmpty || RegExp(r'^[\(\[][^\)\]]*[\)\]]?[.!]?$').hasMatch(t);
}

/// Words from tokens and their times (seconds from [offset]): a token
/// beginning with a space (Whisper) or `▁` (SentencePiece) starts a word, and
/// the word starts at its first token; it ends where the next one starts.
/// Empty where the model gave no times.
List<TranscriptWord> wordsOf(
  List<String> tokens,
  List<double> times,
  Duration offset,
) {
  if (tokens.isEmpty || times.length != tokens.length) {
    return const [];
  }
  Duration at(double seconds) =>
      offset + Duration(microseconds: (seconds * 1e6).round());
  final List<TranscriptWord> words = [];
  final StringBuffer word = StringBuffer();
  double? start;
  void close(double? end) {
    final String text = word.toString().trim();
    final double? from = start;
    if (text.isNotEmpty && from != null) {
      words.add(
        TranscriptWord(
          text: text,
          start: at(from),
          end: end == null ? null : at(end),
        ),
      );
    }
    word.clear();
    start = null;
  }

  for (int i = 0; i < tokens.length; i++) {
    final String token = tokens[i];
    if (token.startsWith('<|') || token.startsWith('[')) continue;
    if (token.startsWith(' ') || token.startsWith('▁')) close(times[i]);
    start ??= times[i];
    word.write(token.replaceAll('▁', ' '));
  }
  close(null);
  return words;
}
