/// The camera recorder for the platform this example runs on.
library;

export 'recorder_io.dart' if (dart.library.js_interop) 'recorder_web.dart';
