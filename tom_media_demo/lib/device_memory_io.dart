import 'dart:io';

/// The machine's memory from `/proc/meminfo` (Linux, where the platform
/// plugin does not report it); null where that file is not there.
Future<int?> totalMemoryBytes() async {
  final File f = File('/proc/meminfo');
  if (!f.existsSync()) return null;
  for (final String line in await f.readAsLines()) {
    final RegExpMatch? m = RegExp(r'^MemTotal:\s+(\d+) kB').firstMatch(line);
    if (m != null) return int.parse(m.group(1)!) * 1024;
  }
  return null;
}
