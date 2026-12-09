/// Recording sound: the panel (the microphone and the format to choose, a
/// level meter, the record button) and the check that records every format
/// offered and verifies what was recorded.
///
/// Both take the API's `MediaAudioRecorder`; the host builds the
/// implementation (for example `tom_media_capture_record`'s
/// `RecordAudioRecorder` with its host) and passes it in.
library;

export 'src/record/audio_recorder_check.dart';
export 'src/record/audio_recorder_panel.dart';
