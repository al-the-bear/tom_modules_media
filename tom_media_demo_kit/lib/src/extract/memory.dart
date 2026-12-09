/// The memory a long run uses, where the platform tells: the process's
/// resident memory natively, the browser's script heap in Chrome; null
/// elsewhere.
library;

export 'memory_none.dart'
    if (dart.library.io) 'memory_io.dart'
    if (dart.library.js_interop) 'memory_web.dart';
