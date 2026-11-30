/// Which platform a recorder runs on.
library;

import 'package:flutter/foundation.dart';
import 'package:tom_media_model/tom_media_model.dart';

/// The platforms the recorder knows, each with what `record` does there.
enum RecorderPlatform {
  macos,
  ios,
  android,
  windows,
  linux,
  web;

  /// The platform this program runs on; null on one the recorder does not
  /// know (Fuchsia).
  static RecorderPlatform? get current {
    if (kIsWeb) return web;
    return switch (defaultTargetPlatform) {
      TargetPlatform.macOS => macos,
      TargetPlatform.iOS => ios,
      TargetPlatform.android => android,
      TargetPlatform.windows => windows,
      TargetPlatform.linux => linux,
      TargetPlatform.fuchsia => null,
    };
  }

  /// Whether a program here is asked for the microphone. A desktop program
  /// on Windows or Linux is not: refusal is a switch in the system settings
  /// or does not exist outside a sandbox.
  bool get asksPermission => this != windows && this != linux;

  /// The compressed formats offered here before they are tested by
  /// starting; WAV is offered everywhere (the package writes it itself).
  ///
  /// Opus is left out on Apple's platforms: `record` says it encodes Opus
  /// there and the recording then fails to start. AAC is left out in the
  /// browser, where Opus in WebM is what every browser records.
  List<AudioFileFormat> get compressedCandidates => switch (this) {
    macos ||
    ios ||
    windows => const [AudioFileFormat.aacLc, AudioFileFormat.flac],
    android || linux => const [
      AudioFileFormat.aacLc,
      AudioFileFormat.opus,
      AudioFileFormat.flac,
    ],
    web => const [AudioFileFormat.opus],
  };
}
