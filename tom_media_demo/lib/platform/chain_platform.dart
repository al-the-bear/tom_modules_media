/// The implementations the demo picks, handed to the chain of
/// `tom_media_demo_kit` as its [ChainPlatform]: the place to read how an
/// application chooses them.
///
/// - Recording: `tom_media_capture_record` (sound) and
///   `tom_media_capture_camera` (video, with its live picture).
/// - Extraction: `tom_media_extract_platform`.
/// - Transcripts: sherpa-onnx with each model of its catalogue
///   (`tom_media_transcribe_sherpa`), Apple's recognizer
///   (`tom_media_transcribe_apple`) and Android's
///   (`tom_media_transcribe_android`).
/// - Analysis: sherpa-onnx's speech detector, speaker analyzer and sound
///   event tagger (`tom_media_analysis_sherpa`), all sharing one engine.
/// - Models: the model store (`tom_media_model_store`), kept where
///   `platform.dart` says, fetched from a mirror where one is named.
library;

import 'package:flutter/widgets.dart' show Size, Widget;
import 'package:tom_media_analysis_dart/tom_media_analysis_dart.dart'
    show DartMusicAnalyzer;
import 'package:tom_media_analysis_sherpa/tom_media_analysis_sherpa.dart';
import 'package:tom_media_capture_camera/tom_media_capture_camera.dart';
import 'package:tom_media_capture_record/tom_media_capture_record.dart';
import 'package:tom_media_demo_kit/chain.dart';
import 'package:tom_media_extract_platform/tom_media_extract_platform.dart';
import 'package:tom_media_sherpa/tom_media_sherpa.dart'
    show sherpaNoTaggingInBrowser;
import 'package:tom_media_transcribe_android/tom_media_transcribe_android.dart';
import 'package:tom_media_transcribe_apple/tom_media_transcribe_apple.dart';
import 'package:tom_media_transcribe_sherpa/tom_media_transcribe_sherpa.dart'
    show SherpaSpeechModels, SherpaTranscriber;

import 'platform.dart' as here;

/// The demo's implementations, for the chain's screen and check.
final class DemoChainPlatform implements ChainPlatform {
  /// Models fetched from [mirror] where given (a browser needs one), the
  /// sherpa-onnx engine started with [threads] threads.
  const DemoChainPlatform({this.mirror, this.threads = 2});

  /// From the `--dart-define`s `MIRROR` (else the platform's
  /// [here.defaultModelMirror]) and `THREADS`.
  factory DemoChainPlatform.fromEnvironment() {
    const String mirror = String.fromEnvironment('MIRROR');
    return DemoChainPlatform(
      mirror: mirror.isEmpty ? here.defaultModelMirror : Uri.parse(mirror),
      threads: const int.fromEnvironment('THREADS', defaultValue: 2),
    );
  }

  final Uri? mirror;
  final int threads;

  @override
  Future<ChainProcessors> start() async => _Processors(
    await here.demoModelStore(mirror: mirror),
    await SherpaEngine.start(threads: threads),
  );

  @override
  Future<MediaAudioRecorder> createAudioRecorder() async =>
      RecordAudioRecorder(host: await here.createRecordHost());

  @override
  ChainCamera createCamera() => _Camera(here.createVideoRecorder());

  @override
  Future<String> saveExport(String name, String text) =>
      here.saveExport(name, text);

  @override
  Future<ChainInbox?> inbox() => here.demoInbox();

  @override
  Future<void Function(String line)> openCheckLog() => here.openCheckLog();
}

/// The extractor, the engines and the analyzers over one model store and
/// one sherpa-onnx engine, which every sherpa-onnx implementation shares.
final class _Processors implements ChainProcessors {
  _Processors(this.store, this.sherpa);

  final MediaModelStore store;
  final SherpaEngine sherpa;

  @override
  final MediaExtractor extractor = PlatformMediaExtractor();

  @override
  late final List<ChainEngine> engines = [
    for (final MediaModel model in SherpaSpeechModels.all)
      ChainEngine(
        id: 'sherpa:${model.id}',
        title: 'sherpa-onnx ${model.title}',
        model: _StoreModel(store, model),
        create: (String locale, TomCancellationToken cancel) async =>
            SherpaTranscriber(
              await store.fetch(model, cancel: cancel),
              vad: await store.fetch(sileroVad, cancel: cancel),
              engine: sherpa,
            ),
      ),
    ChainEngine(
      id: 'apple',
      title: "Apple's Speech framework",
      create: (String locale, _) async => AppleTranscriber(locale: locale),
    ),
    ChainEngine(
      id: 'android',
      title: "Android's SpeechRecognizer",
      create: (String locale, _) async => AndroidTranscriber(locale: locale),
    ),
  ];

  @override
  Future<MediaSpeechDetector> speechDetector({
    TomCancellationToken cancel = TomCancellationToken.none,
  }) async => SherpaSpeechDetector(
    await store.fetch(sileroVad, cancel: cancel),
    engine: sherpa,
  );

  @override
  Future<MediaSpeakerAnalyzer> speakerAnalyzer({
    TomCancellationToken cancel = TomCancellationToken.none,
  }) async => SherpaSpeakerAnalyzer(
    segmentation: await store.fetch(
      SherpaAnalysisModels.speakerSegmentation,
      cancel: cancel,
    ),
    embedding: await store.fetch(
      SherpaAnalysisModels.speakerEmbedding,
      cancel: cancel,
    ),
    engine: sherpa,
  );

  @override
  MediaCapability get soundEvents => sherpa.tagsSoundEvents
      ? const MediaCapability.available()
      : MediaCapability.unavailable(
          [
            sherpaNoTaggingInBrowser.message,
            ?sherpaNoTaggingInBrowser.detail,
          ].join(' '),
        );

  @override
  Future<MediaSoundEventAnalyzer> soundEventAnalyzer({
    TomCancellationToken cancel = TomCancellationToken.none,
  }) async => SherpaSoundEventAnalyzer(
    await store.fetch(SherpaAnalysisModels.cedMini, cancel: cancel),
    engine: sherpa,
  );

  @override
  MediaMusicAnalyzer musicAnalyzer() => DartMusicAnalyzer();

  @override
  Future<List<ChainLicence>> licences() async => [
    for (final ModelLicence l in await store.licences())
      ChainLicence(id: l.id, text: l.toText(), attribution: l.attribution),
  ];

  @override
  Map<String, Object?> get facts => {
    'runsIn': sherpa.runsIn,
    'threads': sherpa.threads,
  };

  @override
  Future<void> dispose() => sherpa.dispose();
}

/// A model of the store's catalogue.
final class _StoreModel implements ChainModel {
  _StoreModel(this.store, this.model);

  final MediaModelStore store;
  final MediaModel model;

  @override
  String get id => model.id;

  @override
  int get downloadSize => model.downloadSize;

  @override
  String get licence => model.licence;

  @override
  Future<bool> isReady() async => await store.find(model) != null;

  @override
  Future<void> fetch({
    void Function(double? fraction)? onProgress,
    TomCancellationToken cancel = TomCancellationToken.none,
  }) => store.fetch(
    model,
    onProgress: onProgress == null
        ? null
        : (ModelProgress p) => onProgress(p.fraction),
    cancel: cancel,
  );
}

/// `tom_media_capture_camera`'s recorder, whose opened camera has the live
/// picture.
final class _Camera implements ChainCamera {
  _Camera(this.recorder);

  @override
  final CameraVideoRecorder recorder;

  @override
  Future<OpenedVideoCamera> open(MediaDevice? camera) async =>
      _OpenCamera(await recorder.open(VideoRecordingSettings(camera: camera)));
}

final class _OpenCamera implements OpenedVideoCamera {
  _OpenCamera(this.camera);

  final OpenedCamera camera;

  @override
  MediaDevice get device => camera.device;

  @override
  bool get isOpen => camera.isOpen;

  @override
  Size? get pictureSize => camera.pictureSize;

  @override
  Widget buildPreview() => camera.buildPreview();

  @override
  Future<RecordingSession> record() => camera.record();

  @override
  Future<void> close() => camera.close();
}
