/// The whole chain of the Tom media modules: record a video or sound (or
/// take the sample video), extract its sound and a frame strip, transcribe
/// it with every engine the host offers side by side, analyse it, show
/// waveform, spectrogram and transcript, export SRT and WebVTT; and the
/// check of the whole chain.
///
/// Over the API packages only: the host implements [ChainPlatform] with the
/// implementations it picked (recorders, camera, extractor, transcript
/// engines, analyzers, model store) and hands it to [ChainScreen],
/// [ChainCheckScreen] or [runChainCheck].
library;

// The chain's camera is the camera module's: one seam for an opened camera.
export 'src/camera/opened_video_camera.dart' show OpenedVideoCamera;
export 'src/camera/video_camera_preview.dart' show VideoCameraPreview;
export 'src/chain/chain.dart';
export 'src/chain/check.dart';
export 'src/chain/check_screen.dart';
export 'src/chain/platform.dart';
export 'src/chain/record_panels.dart';
export 'src/chain/screen.dart';
export 'src/chain/views.dart';
