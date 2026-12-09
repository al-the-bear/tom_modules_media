import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Where a session is kept between starts: `demo_session.json` in the
/// application's support folder, written whole (a temporary file renamed
/// over it, so a crash leaves the last complete one).
final class SessionStore {
  SessionStore(this.file);

  final File file;

  static Future<SessionStore?> here() => named('demo_session.json');

  /// A file of its own in the support folder, kept the same way.
  static Future<SessionStore?> named(String name) async => SessionStore(
    File('${(await getApplicationSupportDirectory()).path}/$name'),
  );

  Future<String?> read() async =>
      file.existsSync() ? file.readAsString() : null;

  Future<void> write(String text) async {
    await file.parent.create(recursive: true);
    final File temp = File('${file.path}.tmp');
    await temp.writeAsString(text, flush: true);
    await temp.rename(file.path);
  }
}

/// Where the reports are written: the application's documents folder
/// (on iOS the Files app and Finder reach it, on Android the app's files).
Future<String?> reportFolder() async =>
    (await getApplicationDocumentsDirectory()).path;

/// Writes [text] to [name] in [folder]; the file's path.
Future<String> writeReportFile(String folder, String name, String text) async {
  final File f = File('$folder/$name');
  await f.parent.create(recursive: true);
  await f.writeAsString(text, flush: true);
  return f.path;
}
