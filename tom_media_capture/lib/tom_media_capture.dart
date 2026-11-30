/// The recording API: what an application records through, whichever
/// implementation stands behind it.
///
/// Interfaces, settings and descriptions only. `tom_media_capture_record`
/// records audio and `tom_media_capture_camera` video; an application names
/// the ones it wants and gets no other's platform code. `testing.dart` has
/// fakes of both interfaces.
library;

export 'package:tom_media_model/tom_media_model.dart';

export 'src/capabilities.dart';
export 'src/permission.dart';
export 'src/recorder.dart';
