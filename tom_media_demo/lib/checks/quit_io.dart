import 'dart:io';

/// Ends the process with [code], once stdout has been written out.
Future<Never> quit(int code) async {
  await stdout.flush();
  exit(code);
}
