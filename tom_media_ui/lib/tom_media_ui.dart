/// Widgets of the Tom media packages: [MediaLevelMeter],
/// [MediaRecordButton], [MediaDevicePicker] and [MediaTranscriptView].
///
/// They take the model's values (`AudioLevel`, `MediaDevice`,
/// `MediaTranscript`) and callbacks, and know no recorder and no engine: an application wires them to whichever
/// implementation it chose. Every text they show is a parameter with an
/// English default.
library;

export 'package:tom_media_model/tom_media_model.dart'
    show
        AudioLevel,
        MediaDevice,
        MediaDeviceKind,
        MediaTranscript,
        TranscriptSegment,
        TranscriptWord;

export 'src/device_picker.dart';
export 'src/level_meter.dart';
export 'src/record_button.dart';
export 'src/transcript_view.dart';
