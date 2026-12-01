/// Sound and still frames out of media files over each platform's own
/// decoders: [PlatformMediaExtractor] implements `tom_media_extract`'s
/// `MediaExtractor` on macOS, iOS, Android, Windows, Linux and the web.
///
/// One plugin package for all six platforms. The browser's half registers
/// itself through Flutter's plugin registration; this entry point holds what
/// is the same everywhere.
library;

export 'package:tom_media_extract/tom_media_extract.dart';

export 'src/backend.dart';
export 'src/converter.dart';
export 'src/extractor.dart';
