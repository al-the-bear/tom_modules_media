/// The audio analysis API: what an application analyses sound through,
/// whichever implementation stands behind it.
///
/// Interfaces only. `tom_media_analysis_dart` measures the signal and
/// estimates tempo and key in pure Dart; `tom_media_analysis_sherpa` finds speech, speakers and sound events
/// with models. `testing.dart` has fakes.
library;

export 'package:tom_media_model/tom_media_model.dart';

export 'src/analyzers.dart';
