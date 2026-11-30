/// Which platform a camera recorder runs on.
library;

import 'package:flutter/foundation.dart';

/// The platforms the camera recorder knows, each with what its plugin does
/// there: `camera` on iOS, Android and the web, `camera_desktop` behind the
/// same API on macOS, Windows and Linux.
enum VideoRecorderPlatform {
  macos,
  ios,
  android,
  windows,
  linux,
  web;

  /// The platform this program runs on; null on one the recorder does not
  /// know (Fuchsia).
  static VideoRecorderPlatform? get current {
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

  /// Whether `camera_desktop` records here.
  bool get isDesktop => this == macos || this == windows || this == linux;

  /// Whether a program here is asked for the camera: a desktop program on
  /// Windows or Linux is not.
  bool get asksPermission => this != windows && this != linux;

  /// Whether a recording can be paused: `camera_desktop` cannot.
  bool get canPause => !isDesktop;

  /// The media type recordings come in: MP4 with H.264 and AAC, in the
  /// browser WebM with VP9 and Opus.
  String get mimeType => this == web ? 'video/webm' : 'video/mp4';
}
