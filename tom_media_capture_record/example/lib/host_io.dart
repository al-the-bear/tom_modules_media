import 'package:path_provider/path_provider.dart';
import 'package:tom_media_capture_record/io.dart';

/// Recordings go into the application's support folder.
Future<RecordHost> createRecordHost() async {
  final dir = await getApplicationSupportDirectory();
  return IoRecordHost(folder: '${dir.path}/recordings');
}
