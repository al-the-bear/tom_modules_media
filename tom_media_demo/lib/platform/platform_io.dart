import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:tom_media_capture_camera/io.dart';
import 'package:tom_media_capture_record/io.dart';
import 'package:tom_media_demo_kit/chain.dart' show ChainInbox;
import 'package:tom_media_model_store/io.dart';

Future<String> _support() async =>
    (await getApplicationSupportDirectory()).path;

/// Models in `models/` of the application's support directory, kept across
/// starts; from [mirror] where given.
Future<MediaModelStore> demoModelStore({Uri? mirror}) async =>
    folderModelStore('${await _support()}/models', baseUrl: mirror);

/// No mirror unless `MIRROR` names one: a native platform fetches the
/// catalogue's own URLs.
Uri? get defaultModelMirror => null;

/// A native application takes its switches from its arguments alone.
List<String> get pageArguments => const [];

/// Audio recordings go into `recordings/` of the support directory.
Future<RecordHost> createRecordHost() async =>
    IoRecordHost(folder: '${await _support()}/recordings');

/// A video recording is a file; one thrown away is deleted.
CameraVideoRecorder createVideoRecorder() => CameraVideoRecorder(
  readBack: readRecordingFile,
  discard: deleteRecordingFile,
);

/// Writes [text] as [name] into `exports/` of the support directory and
/// says where it went.
Future<String> saveExport(String name, String text) async {
  final Directory folder = Directory('${await _support()}/exports');
  await folder.create(recursive: true);
  final File file = File('${folder.path}/$name');
  await file.writeAsString(text);
  return file.path;
}

/// Empties `demo_check.log` in the support directory and answers a
/// function that appends a line to it, flushed at once.
Future<void Function(String line)> openCheckLog() async {
  final File file = File('${await _support()}/demo_check.log');
  file.writeAsStringSync('');
  return (String line) =>
      file.writeAsStringSync('$line\n', mode: FileMode.append, flush: true);
}

/// The folder a file is put into to be opened under *A file*, and the files
/// in it: on Android the application's external files folder (`adb push`
/// reaches it), elsewhere its documents folder (on iOS the Files app and
/// Finder reach it).
Future<ChainInbox?> demoInbox() async {
  final Directory folder = Platform.isAndroid
      ? (await getExternalStorageDirectory() ??
            await getApplicationDocumentsDirectory())
      : await getApplicationDocumentsDirectory();
  await folder.create(recursive: true);
  final List<String> files =
      folder.listSync().whereType<File>().map((File f) => f.path).toList()
        ..sort();
  return ChainInbox(folder: folder.path, files: files);
}

/// Ends the process with [code] (a check run with `EXIT=true`).
void exitApp(int code) => exit(code);
