/// Ending the process with an exit code, where there is one to end.
library;

export 'quit_io.dart' if (dart.library.js_interop) 'quit_web.dart';
