/// What differs between a native platform and the browser: where models,
/// recordings and exports are kept, the folder files are opened from, and
/// the camera recorder.
library;

export 'platform_io.dart' if (dart.library.js_interop) 'platform_web.dart';
