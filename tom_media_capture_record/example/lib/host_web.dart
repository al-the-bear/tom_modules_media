import 'package:tom_media_capture_record/web.dart';

/// Recordings are blobs, a WAV is held in memory.
Future<RecordHost> createRecordHost() async => WebRecordHost();
