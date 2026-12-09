/// A browser keeps no session between visits, and has no documents folder:
/// its report is shared and copied instead.
final class SessionStore {
  static Future<SessionStore?> here() async => null;

  static Future<SessionStore?> named(String name) async => null;

  Future<String?> read() async => null;

  Future<void> write(String text) async {}
}

Future<String?> reportFolder() async => null;

Future<String> writeReportFile(String folder, String name, String text) =>
    throw UnsupportedError('a browser has no documents folder');
