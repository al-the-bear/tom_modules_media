/// The model store on this platform: a folder of the application's support
/// directory, or the browser's origin-private file system.
library;

export 'store_io.dart' if (dart.library.js_interop) 'store_web.dart';
