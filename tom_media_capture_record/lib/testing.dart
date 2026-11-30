/// A stand-in for the `record` plugin, so the recorder is tested without a
/// microphone: [FakeRecordBackend] answers what a test scripts and
/// [MemoryRecordHost] keeps files in memory.
library;

export 'src/fake_backend.dart';
export 'tom_media_capture_record.dart';
