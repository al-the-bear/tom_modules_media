/// Audio analysis over sherpa-onnx, on the device: speech stretches, who
/// speaks when and sound events, and the catalogue of their models for the
/// model store.
library;

export 'package:tom_media_analysis/tom_media_analysis.dart';
export 'package:tom_media_model_store/tom_media_model_store.dart'
    show
        InstalledModel,
        LocalModel,
        MediaModel,
        MediaModelStore,
        ModelLicence,
        ModelProgress,
        ModelProgressCallback;
export 'package:tom_media_sherpa/tom_media_sherpa.dart'
    show SherpaEngine, sileroVad;

export 'src/catalogue.dart';
export 'src/sound_events.dart';
export 'src/speaker_analyzer.dart';
export 'src/speech_detector.dart';
