/// sherpa-onnx's analyzers for the kit's analysis screen and check: the
/// models fetched once into the store, loaded on one engine.
library;

import 'package:tom_media_analysis_sherpa/tom_media_analysis_sherpa.dart';
import 'package:tom_media_demo_kit/analysis.dart';
import 'package:tom_media_transcribe_sherpa/tom_media_transcribe_sherpa.dart'
    show SherpaSpeechModels, SherpaTranscriber;

import 'platform.dart';

/// Opens sherpa-onnx's speech detector (Silero VAD), speaker analyzer
/// (pyannote segmentation and an embedding model) and sound-event analyzer
/// (CED mini) on an engine computing with [threads] threads, the models
/// from [mirror] where given; with `transcriber`, also Whisper base.
///
/// Where the engine has no audio tagging (the browser), the sound-event
/// analyzer is given without its model: its capabilities say why.
AnalysisModelsOpener sherpaAnalysisModels({Uri? mirror, int threads = 2}) =>
    ({bool transcriber = false}) async {
      final MediaModelStore store = await demoModelStore(mirror: mirror);
      final SherpaEngine engine = await SherpaEngine.start(threads: threads);
      try {
        final SherpaSpeechDetector speech = await SherpaSpeechDetector.open(
          await store.fetch(sileroVad),
          engine: engine,
        );
        final SherpaSpeakerAnalyzer speakers = await SherpaSpeakerAnalyzer.open(
          segmentation: await store.fetch(
            SherpaAnalysisModels.speakerSegmentation,
          ),
          embedding: await store.fetch(SherpaAnalysisModels.speakerEmbedding),
          engine: engine,
        );
        final SherpaSoundEventAnalyzer soundEvents = SherpaSoundEventAnalyzer(
          engine.tagsSoundEvents
              ? await store.fetch(SherpaAnalysisModels.cedMini)
              : LocalModel(SherpaAnalysisModels.cedMini, (String p) => p),
          engine: engine,
        );
        return AnalysisModels(
          speech: speech,
          speakers: speakers,
          soundEvents: soundEvents,
          transcriber: transcriber
              ? await SherpaTranscriber.open(
                  await store.fetch(SherpaSpeechModels.whisperBase),
                  vad: await store.fetch(sileroVad),
                  engine: engine,
                )
              : null,
          engine: {'runsIn': engine.runsIn, 'threads': engine.threads},
          licences: () async => [
            for (final ModelLicence l in await store.licences())
              '${l.id}: ${l.licence}',
          ],
          release: engine.dispose,
        );
      } on Object {
        await engine.dispose();
        rethrow;
      }
    };
