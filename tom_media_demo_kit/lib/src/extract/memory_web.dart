import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// The browser's memory in use by scripts (Chrome's `performance.memory`);
/// null where the browser does not tell.
int? get usedMemoryBytes {
  final JSObject performance = globalContext.getProperty('performance'.toJS);
  if (!performance.has('memory')) return null;
  final JSObject memory = performance.getProperty('memory'.toJS);
  return (memory.getProperty('usedJSHeapSize'.toJS) as JSNumber).toDartInt;
}

/// What [usedMemoryBytes] measures.
String? get memoryMeasure => 'script heap';
