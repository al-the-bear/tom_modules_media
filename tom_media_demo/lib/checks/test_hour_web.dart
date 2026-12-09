/// A browser has no file to write an hour into; a picked file is measured
/// instead.
const bool canGenerateTestHour = false;

Future<String> generateTestHour({
  Duration length = const Duration(hours: 1),
  int rate = 16000,
  void Function(double fraction)? onProgress,
}) => throw UnsupportedError('a browser writes no test hour');
