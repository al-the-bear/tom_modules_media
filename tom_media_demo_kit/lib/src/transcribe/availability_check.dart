import 'package:tom_media_transcribe/tom_media_transcribe.dart';

import '../report.dart';
import 'named_transcriber.dart';
import 'speech_fixture.dart';

/// Whether a platform recognizer takes [language] on this device, and
/// whether it keeps its word: asks its capability, then transcribes
/// [fixture] anyway.
///
/// The figures: `available`, the `reason` and `code` of an unavailable one,
/// and `transcript` (what it heard) or `refused` (the error's code and
/// message). A recognizer that says it is available is expected to
/// transcribe, one that says it is not to refuse; [availabilityFailure]
/// names the one that does otherwise.
Future<Map<String, Object?>> checkLanguageAvailability(
  TranscriberOpener open,
  String language, {
  SpeechFixture fixture = SpeechFixture.enClean,
}) async {
  final MediaTranscriber transcriber = await open(
    TranscriberSetup(language: language),
  );
  try {
    final MediaCapability can = await transcriber.capabilities();
    final Map<String, Object?> entry = {
      'available': can.available,
      'reason': ?can.reason,
      'code': ?can.code?.name,
    };
    try {
      final MediaTranscript transcript = await transcriber.transcribe(
        speechChunks(await fixture.samples()),
      );
      entry['transcript'] = transcript.toText();
    } on MediaException catch (e) {
      entry['refused'] = '${e.code.name}: ${e.message}';
    }
    return entry;
  } finally {
    await transcriber.dispose();
  }
}

/// The failure an entry of [checkLanguageAvailability] shows, or null: a
/// recognizer that said it was available and refused, or said it was not
/// and transcribed all the same.
String? availabilityFailure(String language, Map<String, Object?> entry) {
  final bool available = entry['available'] == true;
  if (available && entry.containsKey('refused')) {
    return '$language: available, but refused (${entry['refused']})';
  }
  if (!available && entry.containsKey('transcript')) {
    return '$language: unavailable (${entry['reason']}), but transcribed';
  }
  return null;
}

/// [checkLanguageAvailability] for every one of [languages], each entry
/// under its language in the report, as a check result. [onEntry] is told
/// each entry as it comes (the screen lists them).
Future<DemoCheckResult> runAvailabilityCheck({
  required TranscriberOpener open,
  required List<String> languages,
  SpeechFixture fixture = SpeechFixture.enClean,
  void Function(String language, Map<String, Object?> entry)? onEntry,
}) async {
  final DemoCheckValues check = DemoCheckValues();
  for (final String language in languages) {
    final Map<String, Object?> entry = await checkLanguageAvailability(
      open,
      language,
      fixture: fixture,
    );
    check.report[language] = entry;
    final String? failure = availabilityFailure(language, entry);
    if (failure != null) check.failures.add(failure);
    onEntry?.call(language, entry);
  }
  return check;
}
