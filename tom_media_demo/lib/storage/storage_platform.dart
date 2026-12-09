/// The storage this platform has: GitHub everywhere but the browser, a
/// folder on the desktop.
library;

export 'storage_platform_web.dart'
    if (dart.library.io) 'storage_platform_io.dart';
