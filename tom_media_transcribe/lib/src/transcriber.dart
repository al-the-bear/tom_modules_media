/// The transcriber and what an engine says about itself.
library;

import 'package:tom_media_model/tom_media_model.dart';

/// What an engine is, read before it is opened: what it understands, what
/// its transcripts carry, and where the sound goes.
final class TranscriberDescription {
  const TranscriberDescription({
    required this.engine,
    required this.inputFormat,
    this.languages,
    this.detectsLanguage = false,
    this.wordTimes = false,
    this.confidence = false,
    this.sendsAudio = false,
  });

  /// Reads the JSON form written by [toJson]; a [MediaJsonException] names
  /// the key that is missing or of the wrong type.
  factory TranscriberDescription.fromJson(JsonMap json) {
    T read<T>(String key) {
      final Object? value = json[key];
      if (value is T) {
        return value;
      }
      throw MediaJsonException(
        value == null
            ? 'missing "$key"'
            : '"$key" is ${value.runtimeType}, expected $T',
        json,
      );
    }

    final List<Object?>? languages = read<List<Object?>?>('languages');
    return TranscriberDescription(
      engine: read<String>('engine'),
      inputFormat: PcmFormat.fromJson(
        read<Map<Object?, Object?>>('inputFormat').cast(),
      ),
      languages: languages == null
          ? null
          : [
              for (final Object? tag in languages)
                if (tag is String)
                  tag
                else
                  throw MediaJsonException('"languages" holds $tag', json),
            ],
      detectsLanguage: read<bool>('detectsLanguage'),
      wordTimes: read<bool>('wordTimes'),
      confidence: read<bool>('confidence'),
      sendsAudio: read<bool>('sendsAudio'),
    );
  }

  /// The engine and model as they name themselves; a transcript carries it
  /// in [MediaTranscript.engine].
  final String engine;

  /// The format the engine takes sound in; [MediaTranscriber.transcribe] is
  /// given chunks of it.
  final PcmFormat inputFormat;

  /// The languages understood, as BCP 47 tags; null when the engine takes
  /// very many (it then [detectsLanguage]).
  final List<String>? languages;

  /// Whether the engine finds the language itself when none is given.
  final bool detectsLanguage;

  /// Whether transcripts carry the time of each word.
  final bool wordTimes;

  /// Whether transcripts carry a confidence.
  final bool confidence;

  /// Whether the sound leaves the device. An application reads this before
  /// it opens the engine and tells its user.
  final bool sendsAudio;

  /// Whether [language] (a BCP 47 tag) is understood, by its primary
  /// subtag: `de-AT` is understood where `de` is.
  bool understands(String language) {
    final List<String>? known = languages;
    if (known == null) {
      return true;
    }
    String primary(String tag) => tag.split(RegExp('[-_]')).first.toLowerCase();
    return known.any((k) => primary(k) == primary(language));
  }

  JsonMap toJson() => {
    'engine': engine,
    'inputFormat': inputFormat.toJson(),
    if (languages != null) 'languages': languages,
    'detectsLanguage': detectsLanguage,
    'wordTimes': wordTimes,
    'confidence': confidence,
    'sendsAudio': sendsAudio,
  };

  @override
  bool operator ==(Object other) =>
      other is TranscriberDescription &&
      other.engine == engine &&
      other.inputFormat == inputFormat &&
      _sameLanguages(other.languages, languages) &&
      other.detectsLanguage == detectsLanguage &&
      other.wordTimes == wordTimes &&
      other.confidence == confidence &&
      other.sendsAudio == sendsAudio;

  static bool _sameLanguages(List<String>? a, List<String>? b) {
    if (a == null || b == null) {
      return a == b;
    }
    if (a.length != b.length) {
      return false;
    }
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) {
        return false;
      }
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    engine,
    inputFormat,
    detectsLanguage,
    wordTimes,
    confidence,
    sendsAudio,
  );

  @override
  String toString() => 'TranscriberDescription($engine)';
}

/// Turns sound into a transcript.
abstract interface class MediaTranscriber {
  /// What this engine is.
  TranscriberDescription get description;

  /// Whether the engine can be used here and now (the model is there, the
  /// permission is given, the platform has it); asked before anything is
  /// started.
  Future<MediaCapability> capabilities({
    TomCancellationToken cancel = TomCancellationToken.none,
  });

  /// The transcript of [sound], whose chunks are in
  /// [TranscriberDescription.inputFormat] and follow each other from the
  /// start. [language] (a BCP 47 tag) sets the language; null lets the
  /// engine detect it, or use its default where it cannot. Long sound is
  /// worked through piece by piece, [onProgress] told as it goes.
  ///
  /// Throws a [MediaException], or [TomOperationCancelled] when [cancel] is
  /// cancelled.
  Future<MediaTranscript> transcribe(
    Stream<AudioChunk> sound, {
    String? language,
    MediaProgressCallback? onProgress,
    TomCancellationToken cancel = TomCancellationToken.none,
  });

  /// Releases the engine and its model.
  Future<void> dispose();
}
