/// A transcriber that recognises nothing: a test scripts what it answers.
library;

import 'package:tom_media_model/tom_media_model.dart';

import 'transcriber.dart';

/// A transcriber for tests: it reads the sound it is given to its end and
/// answers [transcript], or a transcript [answer] makes from what it heard.
class FakeTranscriber implements MediaTranscriber {
  FakeTranscriber({
    this.description = const TranscriberDescription(
      engine: 'fake',
      inputFormat: PcmFormat.speech,
      detectsLanguage: true,
    ),
    this.capability = const MediaCapability.available(),
    MediaTranscript? transcript,
    this.answer,
  }) : transcript =
           transcript ??
           const MediaTranscript(
             engine: 'fake',
             language: 'en',
             segments: [
               TranscriptSegment(
                 start: Duration.zero,
                 end: Duration(seconds: 1),
                 text: 'Hello.',
               ),
             ],
           );

  @override
  TranscriberDescription description;

  /// What [capabilities] answers.
  MediaCapability capability;

  /// What [transcribe] answers when [answer] is null.
  MediaTranscript transcript;

  /// Makes the transcript from the length of the sound heard and the
  /// language asked for.
  MediaTranscript Function(Duration heard, String? language)? answer;

  /// The language of every [transcribe] call, in order.
  final List<String?> languages = [];

  /// The length of the sound of every [transcribe] call, in order.
  final List<Duration> heard = [];

  bool disposed = false;

  @override
  Future<MediaCapability> capabilities({
    TomCancellationToken cancel = TomCancellationToken.none,
  }) async {
    if (cancel.isCancelled) {
      throw TomOperationCancelled('capabilities', cancel.reason);
    }
    return capability;
  }

  @override
  Future<MediaTranscript> transcribe(
    Stream<AudioChunk> sound, {
    String? language,
    MediaProgressCallback? onProgress,
    TomCancellationToken cancel = TomCancellationToken.none,
  }) async {
    capability.ensure();
    if (language != null && !description.understands(language)) {
      throw MediaUnsupported('This engine does not understand "$language".');
    }
    Duration length = Duration.zero;
    await for (final AudioChunk chunk in sound) {
      if (cancel.isCancelled) {
        throw TomOperationCancelled('transcribe', cancel.reason);
      }
      if (chunk.format != description.inputFormat) {
        throw MediaFailed(
          'The sound is ${chunk.format}, the engine takes '
          '${description.inputFormat}.',
        );
      }
      length = chunk.end;
      onProgress?.call(MediaProgress(done: length));
    }
    if (cancel.isCancelled) {
      throw TomOperationCancelled('transcribe', cancel.reason);
    }
    languages.add(language);
    heard.add(length);
    return answer?.call(length, language) ?? transcript;
  }

  @override
  Future<void> dispose() async {
    disposed = true;
  }
}
