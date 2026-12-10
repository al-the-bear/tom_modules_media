/// The seam between the chain and the implementations: what a host (an
/// example, the demo application) implements and hands over, so that the
/// chain's logic, screen and check depend on the API packages only.
library;

import 'package:tom_media_analysis/tom_media_analysis.dart';
import 'package:tom_media_capture/tom_media_capture.dart';
import 'package:tom_media_extract/tom_media_extract.dart';
import 'package:tom_media_transcribe/tom_media_transcribe.dart';

import '../camera/opened_video_camera.dart';

/// What the chain needs of the platform it runs on, implemented by the host
/// with the implementations it picked: the processors it starts, the
/// recorders it makes, and where its files go.
///
/// The chain never names an implementation; an application that takes the
/// chain's screen or check chooses them here, and nowhere else.
abstract interface class ChainPlatform {
  /// Starts what processes media (the extractor, the transcript engines,
  /// the analyzers and what they share, a model store, an engine running in
  /// an isolate or a Web Worker). Each call answers processors of their own;
  /// the caller disposes them. Throws a [MediaException] when they cannot
  /// start, which the screen shows.
  Future<ChainProcessors> start();

  /// A new recorder of sound from a microphone; the caller disposes it.
  Future<MediaAudioRecorder> createAudioRecorder();

  /// A new camera recorder with a live picture; the caller disposes its
  /// [ChainCamera.recorder].
  ChainCamera createCamera();

  /// Keeps [text] as a file named [name] (written to a folder, or offered
  /// as a download in a browser) and says where it went, in words.
  Future<String> saveExport(String name, String text);

  /// The folder a user puts files into to open them on the chain's screen
  /// (*A file*), with the files in it; null where there is no such folder
  /// (a browser opens a file by its URL).
  Future<ChainInbox?> inbox();

  /// Opens the check's log, emptied, and answers a function that appends a
  /// line to it at once: a check started as an application has no console
  /// to read. A host without one answers a function that does nothing.
  Future<void Function(String line)> openCheckLog();
}

/// What processes media for the chain, started by [ChainPlatform.start]:
/// the analysis of the levels is the kit's own (`tom_media_analysis_dart`),
/// everything else is the host's.
abstract interface class ChainProcessors {
  /// Reads the facts, the sound and the frames of a source.
  MediaExtractor get extractor;

  /// Every transcript engine the host offers, in the order they are shown
  /// and tried; whether one can run here is asked of its transcriber.
  List<ChainEngine> get engines;

  /// A new detector of the stretches of speech; the caller disposes it.
  /// It may fetch what it needs first, which [cancel] stops.
  Future<MediaSpeechDetector> speechDetector({
    TomCancellationToken cancel = TomCancellationToken.none,
  });

  /// A new analyzer of who speaks when; the caller disposes it.
  Future<MediaSpeakerAnalyzer> speakerAnalyzer({
    TomCancellationToken cancel = TomCancellationToken.none,
  });

  /// Whether sound events can be named here, asked before
  /// [soundEventAnalyzer] so that nothing is fetched where they cannot; its
  /// reason is shown in their place.
  MediaCapability get soundEvents;

  /// A new analyzer of the kinds of sound heard; the caller disposes it.
  /// Only asked for where [soundEvents] is available.
  Future<MediaSoundEventAnalyzer> soundEventAnalyzer({
    TomCancellationToken cancel = TomCancellationToken.none,
  });

  /// A new analyzer of the tempo and the key; the caller disposes it. One
  /// analyzer measures one sound (`tom_media_analysis_dart`'s
  /// `DartMusicAnalyzer` in the examples and the demo).
  MediaMusicAnalyzer musicAnalyzer();

  /// The licences and attributions of the models fetched so far, for the
  /// user to read and the check to hold to.
  Future<List<ChainLicence>> licences();

  /// How the processors run, as JSON, for the head of the check's report
  /// (for example where the engine runs and with how many threads).
  Map<String, Object?> get facts;

  /// Stops what [ChainPlatform.start] started.
  Future<void> dispose();
}

/// A transcript engine the chain offers: a name, the model it needs
/// fetched (if any) and how its transcriber is made.
///
/// A value rather than an interface: a host lists its engines, each with a
/// function that makes the transcriber of its implementation.
final class ChainEngine {
  const ChainEngine({
    required this.id,
    required this.title,
    required this.create,
    this.model,
  });

  /// Short and unique, what the check's bounds and the screen's keys use:
  /// `sherpa:<model id>` for a sherpa-onnx model, `apple`, `android` for
  /// the platforms' own recognizers.
  final String id;

  /// The engine's name for a user.
  final String title;

  /// The model the engine needs downloaded before [create]; null for an
  /// engine that needs nothing fetched (a platform's own recognizer).
  final ChainModel? model;

  /// Makes the transcriber for [locale] (a BCP 47 tag), its [model] being
  /// there; the caller disposes it.
  final Future<MediaTranscriber> Function(
    String locale,
    TomCancellationToken cancel,
  )
  create;
}

/// A model an engine needs downloaded, over the host's model store.
abstract interface class ChainModel {
  /// The model's id in its catalogue (what the check's `MODELS` names).
  String get id;

  /// The size of its download in bytes, shown before it is fetched.
  int get downloadSize;

  /// The short name of its licence, shown before it is fetched.
  String get licence;

  /// Whether it is downloaded already.
  Future<bool> isReady();

  /// Downloads it unless it is there, telling [onProgress] the fraction done
  /// (null while unknown). Throws a [MediaException] when it fails.
  Future<void> fetch({
    void Function(double? fraction)? onProgress,
    TomCancellationToken cancel = TomCancellationToken.none,
  });
}

/// The licence of a model fetched.
final class ChainLicence {
  const ChainLicence({required this.id, required this.text, this.attribution});

  /// The model's id.
  final String id;

  /// What a user reads: the model, its licence and where it is written.
  final String text;

  /// The attribution its licence asks for, where it asks for one.
  final String? attribution;
}

/// A camera recorder whose live picture is shown while it records: the API
/// recorder ([MediaVideoRecorder]) starts and stops recordings but has no
/// picture, so the host opens the camera with its implementation.
abstract interface class ChainCamera {
  /// The recorder: its permission, capabilities and cameras.
  MediaVideoRecorder get recorder;

  /// Opens [camera] (the system's default when null) and starts its live
  /// picture. Throws a [MediaException].
  Future<OpenedVideoCamera> open(MediaDevice? camera);
}

/// The folder files are opened from on the chain's screen, and the files in
/// it, by path.
final class ChainInbox {
  const ChainInbox({required this.folder, required this.files});

  final String folder;
  final List<String> files;
}
