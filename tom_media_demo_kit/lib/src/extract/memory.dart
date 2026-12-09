/// The memory a long run uses, where the platform tells: the browser's
/// script heap (Chrome); null elsewhere.
library;

export 'memory_none.dart' if (dart.library.js_interop) 'memory_web.dart';
