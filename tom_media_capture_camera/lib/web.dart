/// The camera recorder's half in the browser: a recording thrown away
/// releases its blob. The browser records WebM, whose header is not read
/// back.
///
/// ```dart
/// final recorder = CameraVideoRecorder(discard: releaseRecordingUrl);
/// ```
library;

import 'package:web/web.dart' as web;

export 'tom_media_capture_camera.dart';

/// Releases the blob behind a recording's `blob:` URL.
Future<void> releaseRecordingUrl(String url) async {
  if (url.startsWith('blob:')) web.URL.revokeObjectURL(url);
}
