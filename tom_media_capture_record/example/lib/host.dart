/// The recorder's host for the platform this example runs on.
library;

export 'host_io.dart' if (dart.library.js_interop) 'host_web.dart';
