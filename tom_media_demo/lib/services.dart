import 'package:flutter/foundation.dart';
import 'package:tom_media_capture_camera/tom_media_capture_camera.dart';
import 'package:tom_media_capture_record/tom_media_capture_record.dart';
import 'package:tom_media_analysis_dart/tom_media_analysis_dart.dart'
    show DartMusicAnalyzer;
import 'package:tom_media_demo_kit/analysis.dart';
import 'package:tom_media_demo_kit/camera.dart';
import 'package:tom_media_demo_kit/transcribe.dart';
import 'package:tom_media_extract_platform/tom_media_extract_platform.dart';
import 'package:tom_media_transcribe_android/tom_media_transcribe_android.dart';
import 'package:tom_media_transcribe_apple/tom_media_transcribe_apple.dart';

import 'platform/analysis_models.dart';
import 'platform/camera_opener.dart';
import 'platform/chain_platform.dart';
import 'platform/platform.dart';
import 'platform/sherpa_transcribers.dart';
import 'storage/storage_hub.dart';

/// How the demo was started: where the models come from and how many
/// threads sherpa-onnx uses.
final class DemoConfig {
  const DemoConfig({this.mirror, this.threads = 2});

  /// From the `--dart-define`s `MIRROR` (a folder holding the model files
  /// with CORS headers; a browser needs one, GitHub's release files carry
  /// none) and `THREADS`. Without `MIRROR` a browser takes its own origin's
  /// `/models/` (the demo's server), a native platform none.
  factory DemoConfig.fromEnvironment() {
    const String mirror = String.fromEnvironment('MIRROR');
    return DemoConfig(
      mirror: mirror.isEmpty ? defaultModelMirror : Uri.parse(mirror),
      threads: const int.fromEnvironment('THREADS', defaultValue: 2),
    );
  }

  final Uri? mirror;
  final int threads;
}

/// The implementations the demo picks — every one there is — each made
/// when a page first needs it and kept for the run.
final class DemoServices {
  DemoServices(this.config, {StorageHub? storage})
    : storage = storage ?? StorageHub(device: 'device');

  final DemoConfig config;

  /// Where the demo opens and saves (a GitHub repository, a folder).
  final StorageHub storage;

  /// The platform's extractor.
  late final MediaExtractor extractor = PlatformMediaExtractor();

  Future<RecordAudioRecorder>? _audioRecorder;

  /// The `record` plugin's recorder, its recordings kept where
  /// `platform.dart` says.
  Future<RecordAudioRecorder> audioRecorder() =>
      _audioRecorder ??= _createAudioRecorder();

  static Future<RecordAudioRecorder> _createAudioRecorder() async =>
      RecordAudioRecorder(host: await createRecordHost());

  /// The `camera` plugin's recorder and the opener of its live picture.
  late final CameraVideoRecorder videoRecorder = createVideoRecorder();
  late final VideoCameraOpener openCamera = openerOf(videoRecorder);

  /// Every implementation, for the whole chain.
  late final DemoChainPlatform chain = DemoChainPlatform(
    mirror: config.mirror,
    threads: config.threads,
  );

  /// `tom_media_analysis_dart`'s tempo and key analyzer, a new one per
  /// sound.
  final MusicAnalyzerFactory musicAnalyzer = DartMusicAnalyzer.new;

  /// sherpa-onnx's analyzers, opened for each analysis.
  late final AnalysisModelsOpener analysisModels = sherpaAnalysisModels(
    mirror: config.mirror,
    threads: config.threads,
  );

  bool get _apple =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.iOS);
  bool get _android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Apple's recognizer, per language, held to its measured bounds.
  NamedTranscriber get apple => NamedTranscriber(
    name: 'apple',
    opensPerLanguage: true,
    open: (TranscriberSetup setup) async =>
        AppleTranscriber(locale: setup.language ?? 'en-US'),
    werBounds: measuredWerBounds['apple']!,
  );

  /// Android's recognizer, per language (no bound is measured for it).
  Future<MediaTranscriber> openAndroid(TranscriberSetup setup) async =>
      AndroidTranscriber(locale: setup.language ?? 'en-US');

  /// The transcript engines of this platform: sherpa-onnx's three models,
  /// and Apple's or Android's recognizer where there is one.
  List<NamedTranscriber> transcribers() => [
    for (final String name in modelsByName.keys)
      sherpaTranscriber(name, mirror: config.mirror),
    if (_apple) apple,
    if (_android)
      NamedTranscriber(
        name: 'android',
        opensPerLanguage: true,
        open: openAndroid,
      ),
  ];

  /// Whether this platform has Apple's or Android's recognizer.
  bool get hasPlatformRecognizer => _apple || _android;
  bool get hasAppleRecognizer => _apple;
  bool get isAndroid => _android;
}
