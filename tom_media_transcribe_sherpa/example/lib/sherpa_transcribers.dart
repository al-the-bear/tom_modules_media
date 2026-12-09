/// The sherpa models as the kit's transcribers: each fetched into the
/// platform's store and opened over Silero VAD, held to the word error
/// rates measured for it (§ 13.2 of the audio/video research, the highest
/// measured value plus three points); and the check that runs them with
/// the speaker separation.
library;

import 'package:tom_media_analysis_sherpa/tom_media_analysis_sherpa.dart'
    show SherpaAnalysisModels, SherpaSpeakerAnalyzer;
import 'package:tom_media_demo_kit/transcribe.dart';
import 'package:tom_media_transcribe_sherpa/tom_media_transcribe_sherpa.dart';

import 'store.dart';

/// The models by the name a transcript gives them.
final Map<String, MediaModel> modelsByName = {
  'whisper-base': SherpaSpeechModels.whisperBase,
  'whisper-small': SherpaSpeechModels.whisperSmall,
  'parakeet-v3': SherpaSpeechModels.parakeetV3,
};

/// The model [name] (a key of [modelsByName]) as a transcriber of the kit:
/// opening fetches Silero VAD and the model into the store (from [mirror]
/// where given), reporting the fetch and the load times, and opens it on
/// [engine] (its own engine when null). Parakeet is held to giving word
/// times; Whisper's sherpa-onnx exports have none.
NamedTranscriber sherpaTranscriber(
  String name, {
  Uri? mirror,
  SherpaEngine? engine,
}) {
  final MediaModel model = modelsByName[name]!;
  return NamedTranscriber(
    name: name,
    werBounds: measuredWerBounds[name]!,
    holdsWordTimes: name == 'parakeet-v3',
    open: (TranscriberSetup setup) async {
      final MediaModelStore store = await exampleModelStore(mirror: mirror);
      final LocalModel vad = await store.fetch(sileroVad, cancel: setup.cancel);
      final Stopwatch clock = Stopwatch()..start();
      final LocalModel local = await store.fetch(
        model,
        cancel: setup.cancel,
        onProgress: (ModelProgress p) {
          setup.progress('fetching $name', p.fraction);
          if (p.received == p.total) setup.log('$name fetched');
        },
      );
      setup.figures['fetchMs'] = clock.elapsedMilliseconds;
      setup.progress('loading $name');
      clock.reset();
      final SherpaTranscriber transcriber = await SherpaTranscriber.open(
        local,
        vad: vad,
        engine: engine,
      );
      setup.figures['loadMs'] = clock.elapsedMilliseconds;
      return transcriber;
    },
  );
}

/// Every fixture through every model of [models] (names of [werBounds]) on
/// one engine of [threads] threads, models from [mirror] where given;
/// [speakers] adds the speaker separation of `en_two` (pyannote
/// segmentation and 3D-Speaker CAM++, fetched like the speech models).
/// The report starts with the engine and its threads and ends with the
/// licences of the models fetched.
Future<TranscriptionCheckResult> runSherpaTranscriptCheck({
  required List<String> models,
  Uri? mirror,
  bool speakers = false,
  int threads = 4,
  void Function(String line)? log,
}) async {
  final MediaModelStore store = await exampleModelStore(mirror: mirror);
  final SherpaEngine engine = await SherpaEngine.start(threads: threads);
  try {
    final TranscriptionCheckResult check = await runTranscriptionCheck(
      transcribers: [
        for (final String name in models)
          if (modelsByName.containsKey(name))
            sherpaTranscriber(name, mirror: mirror, engine: engine),
      ],
      speakers: speakers
          ? SpeakerSeparationCheck(
              open: () async => SherpaSpeakerAnalyzer.open(
                segmentation: await store.fetch(
                  SherpaAnalysisModels.speakerSegmentation,
                ),
                embedding: await store.fetch(
                  SherpaAnalysisModels.speakerEmbedding,
                ),
                engine: engine,
              ),
            )
          : null,
      about: {'engine': engine.runsIn, 'threads': engine.threads},
      log: log,
    );
    for (final String name in models) {
      if (!modelsByName.containsKey(name)) {
        check.failures.add('$name: no such model');
      }
    }
    final List<ModelLicence> licences = await store.licences();
    check.report['licences'] = [for (final ModelLicence l in licences) l.id];
    return check;
  } finally {
    await engine.dispose();
  }
}
