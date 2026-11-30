/// Reading and writing the JSON forms of the model's values.
///
/// A value's map has a fixed key order, leaves out what is null, holds
/// durations as whole milliseconds (`…Ms`) and binary data as base64. Reading
/// names the key that is missing or of the wrong type.
library;

import 'dart:convert';
import 'dart:typed_data';

/// A JSON object as the model reads and writes it.
typedef JsonMap = Map<String, Object?>;

/// The JSON form of a value was not what its type reads.
final class MediaJsonException implements FormatException {
  const MediaJsonException(this.message, [this.source]);

  @override
  final String message;

  @override
  final Object? source;

  @override
  int? get offset => null;

  @override
  String toString() => 'MediaJsonException: $message';
}

/// The value of [key] in [map] as a [T]; a [MediaJsonException] names the key
/// when it is missing or of another type.
T jsonRequired<T extends Object>(JsonMap map, String key) {
  final Object? value = map[key];
  if (value is T) {
    return value;
  }
  if (T == double && value is num) {
    return value.toDouble() as T;
  }
  throw MediaJsonException(
    value == null
        ? 'missing "$key"'
        : '"$key" is ${value.runtimeType}, expected $T',
    map,
  );
}

/// The value of [key] in [map] as a [T], or null when the key is absent.
T? jsonOptional<T extends Object>(JsonMap map, String key) =>
    map[key] == null ? null : jsonRequired<T>(map, key);

/// The list under [key], each element read with [read]; empty when absent.
List<T> jsonList<T>(JsonMap map, String key, T Function(JsonMap) read) => [
  for (final Object? item
      in jsonOptional<List<Object?>>(map, key) ?? const <Object?>[])
    if (item is Map)
      read(item.cast<String, Object?>())
    else
      throw MediaJsonException('"$key" holds ${item.runtimeType}', map),
];

/// A duration as whole milliseconds.
int durationToJson(Duration value) => value.inMilliseconds;

/// The duration under [key], held as milliseconds.
Duration jsonDuration(JsonMap map, String key) =>
    Duration(milliseconds: jsonRequired<num>(map, key).round());

/// The duration under [key], or null when the key is absent.
Duration? jsonOptionalDuration(JsonMap map, String key) =>
    map[key] == null ? null : jsonDuration(map, key);

/// Bytes as base64.
String bytesToJson(Uint8List bytes) => base64Encode(bytes);

/// The bytes under [key], held as base64.
Uint8List jsonBytes(JsonMap map, String key) {
  try {
    return base64Decode(jsonRequired<String>(map, key));
  } on FormatException {
    throw MediaJsonException('"$key" is not base64', map);
  }
}

/// 32-bit floats as base64 of their little-endian bytes.
String floatsToJson(Float32List values) {
  final ByteData data = ByteData(values.length * 4);
  for (int i = 0; i < values.length; i++) {
    data.setFloat32(i * 4, values[i], Endian.little);
  }
  return base64Encode(data.buffer.asUint8List());
}

/// The 32-bit floats under [key], held as base64 of little-endian bytes.
Float32List jsonFloats(JsonMap map, String key) {
  final Uint8List bytes = jsonBytes(map, key);
  if (bytes.length % 4 != 0) {
    throw MediaJsonException('"$key" is not a whole number of floats', map);
  }
  final ByteData data = ByteData.sublistView(bytes);
  return Float32List.fromList([
    for (int i = 0; i < bytes.length; i += 4) data.getFloat32(i, Endian.little),
  ]);
}

/// The enum value named [name], or a [MediaJsonException] naming [key].
T enumFromJson<T extends Enum>(List<T> values, JsonMap map, String key) {
  final String name = jsonRequired<String>(map, key);
  for (final T value in values) {
    if (value.name == name) {
      return value;
    }
  }
  throw MediaJsonException(
    '"$key" is "$name", not one of '
    '${values.map((v) => v.name).join(', ')}',
    map,
  );
}

/// Whether two lists hold equal elements in the same order.
bool listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) {
    return true;
  }
  if (a.length != b.length) {
    return false;
  }
  for (int i = 0; i < a.length; i++) {
    if (a[i] != b[i]) {
      return false;
    }
  }
  return true;
}
