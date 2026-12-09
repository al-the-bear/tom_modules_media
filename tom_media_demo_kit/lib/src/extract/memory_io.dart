import 'dart:io';

/// The memory the process holds in RAM (its resident set), which grows with
/// a file read whole and stays level with one streamed.
int? get usedMemoryBytes => ProcessInfo.currentRss;

/// What [usedMemoryBytes] measures.
String? get memoryMeasure => 'process resident set';
