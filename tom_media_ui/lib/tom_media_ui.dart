/// Widgets of the Tom media packages: [MediaLevelMeter],
/// [MediaRecordButton] and [MediaDevicePicker].
///
/// They take the model's values (`AudioLevel`, `MediaDevice`) and callbacks,
/// and know no recorder: an application wires them to whichever
/// implementation it chose. Every text they show is a parameter with an
/// English default.
library;

export 'package:tom_media_model/tom_media_model.dart'
    show AudioLevel, MediaDevice, MediaDeviceKind;

export 'src/device_picker.dart';
export 'src/level_meter.dart';
export 'src/record_button.dart';
