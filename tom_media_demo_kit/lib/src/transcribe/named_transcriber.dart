import 'package:tom_media_transcribe/tom_media_transcribe.dart';

/// Opens a transcriber for a screen or a check of the kit.
///
/// The seam between the kit and an implementation: the kit knows only
/// [MediaTranscriber], the host (an example, the demo application) knows
/// how its engine is made — a model fetched from the store, a recognizer
/// for one language. The kit disposes what it is given.
typedef TranscriberOpener =
    Future<MediaTranscriber> Function(TranscriberSetup setup);

/// What a [TranscriberOpener] is given: the language, if the engine needs
/// one when it is made, and where to tell how opening goes.
final class TranscriberSetup {
  TranscriberSetup({
    this.language,
    this.cancel = TomCancellationToken.none,
    void Function(String note, double? fraction)? onProgress,
    void Function(String line)? log,
  }) : _onProgress = onProgress,
       _log = log;

  /// The language to make the recognizer for (a BCP 47 tag); null when the
  /// transcriber is opened once for every language
  /// ([NamedTranscriber.opensPerLanguage] false).
  final String? language;

  /// Cancels a long opening, such as a model download.
  final TomCancellationToken cancel;

  final void Function(String note, double? fraction)? _onProgress;
  final void Function(String line)? _log;

  /// Figures of the opening the opener wants in the check's report, such as
  /// how long the model took to fetch and to load (`fetchMs`, `loadMs`).
  final Map<String, Object?> figures = {};

  /// Tells the screen what opening is doing ([note], e.g. "fetching
  /// whisper-base") and how far it is ([fraction] 0..1, null when unknown).
  void progress(String note, [double? fraction]) =>
      _onProgress?.call(note, fraction);

  /// Adds [line] to the check's log.
  void log(String line) => _log?.call(line);
}

/// A transcriber as the screens list it and the check holds it: its name,
/// how to open it, and the word error rates it is held to.
///
/// The bounds are the engine's, not the kit's: each engine (a sherpa model,
/// a platform recognizer) was measured on the fixtures, and its bound is
/// the highest value measured plus a margin. So the host passes them in.
final class NamedTranscriber {
  const NamedTranscriber({
    required this.name,
    required this.open,
    this.werBounds = const {},
    this.opensPerLanguage = false,
    this.holdsWordTimes = false,
  });

  /// The name shown and reported, e.g. `whisper-base` or `apple`.
  final String name;

  /// Opens the transcriber.
  final TranscriberOpener open;

  /// The highest word error rate allowed, in percent, by fixture name
  /// (`en_clean`, ...). The check runs exactly the fixtures named here, in
  /// `SpeechFixture.all`'s order; the screen offers every fixture.
  final Map<String, int> werBounds;

  /// Whether the transcriber must be made for one language (Apple's and
  /// Android's recognizers): it is then opened per fixture with the
  /// fixture's language. Otherwise it is opened once and detects the
  /// language or speaks the one its model has.
  final bool opensPerLanguage;

  /// Whether the check fails when no transcript carries a word time: for an
  /// engine whose word times are part of what it is chosen for.
  final bool holdsWordTimes;
}
