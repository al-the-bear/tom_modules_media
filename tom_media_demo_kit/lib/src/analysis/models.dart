/// The seam between the analysis screen and check and the implementation
/// that runs the models: the host opens the analyzers, the kit only uses
/// them through the `tom_media_analysis` interfaces.
library;

import 'package:tom_media_analysis/tom_media_analysis.dart';
import 'package:tom_media_transcribe/tom_media_transcribe.dart';

/// The analyzers that work with models, opened by the host.
///
/// The kit names no implementation: an example opens sherpa-onnx's, the
/// demo application whichever it offers. Whatever must outlive the
/// analyzers (an engine, a model store) stays with the host and is let go
/// of by [release].
final class AnalysisModels {
  AnalysisModels({
    required this.speech,
    required this.speakers,
    required this.soundEvents,
    this.transcriber,
    this.engine = const {},
    this.licences,
    this.release,
  });

  /// Finds the stretches of speech.
  final MediaSpeechDetector speech;

  /// Tells who speaks when.
  final MediaSpeakerAnalyzer speakers;

  /// Names the kinds of sound. Always given, even where it cannot work:
  /// its [MediaAnalyzer.capabilities] says whether it does here and why
  /// not, which the screen shows and the check holds to its expectation.
  final MediaSoundEventAnalyzer soundEvents;

  /// Transcribes, so the check can join a transcript with the speakers;
  /// only opened when asked for (see [AnalysisModelsOpener]).
  final MediaTranscriber? transcriber;

  /// What runs the models (where, with how many threads), as JSON for the
  /// check's report, so a figure is read with the machinery that made it.
  final Map<String, Object?> engine;

  /// The licences of the models used, one line each, for the report.
  final Future<List<String>> Function()? licences;

  /// Lets go of what the host holds beside the analyzers (an engine);
  /// called by [dispose] after the analyzers are disposed.
  final Future<void> Function()? release;

  /// Disposes every analyzer, then [release]s the host's part.
  Future<void> dispose() async {
    await transcriber?.dispose();
    await soundEvents.dispose();
    await speakers.dispose();
    await speech.dispose();
    await release?.call();
  }
}

/// Opens the [AnalysisModels]: fetches the models where needed and loads
/// them. [transcriber] asks for a [AnalysisModels.transcriber] too; the
/// screen never asks, the check only when it joins a transcript.
typedef AnalysisModelsOpener =
    Future<AnalysisModels> Function({bool transcriber});
