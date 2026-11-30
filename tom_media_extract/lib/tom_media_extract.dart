/// The extraction API: what an application reads a media file through,
/// whichever implementation stands behind it.
///
/// Interfaces and descriptions only. `tom_media_extract_platform` implements
/// it over each platform's own decoders; `testing.dart` has a fake.
library;

export 'package:tom_media_model/tom_media_model.dart';

export 'src/extractor.dart';
