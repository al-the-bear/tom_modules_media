/// Audio recording over the `record` plugin: [RecordAudioRecorder]
/// implements `tom_media_capture`'s `MediaAudioRecorder` on macOS, Windows,
/// Linux, iOS, Android and the web.
///
/// The recorder takes a host for what `record` does not cover — where files
/// go, which programs are installed, writing a WAV, reading a recording
/// back: `io.dart` has the host for a file system, `web.dart` the
/// browser's. This entry point holds what is the same on every platform.
library;

export 'package:tom_media_capture/tom_media_capture.dart';

export 'src/backend.dart';
export 'src/host.dart';
export 'src/platform.dart';
export 'src/recorder.dart';
export 'src/wav.dart';
