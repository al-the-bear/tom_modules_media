/// The values the Tom media packages exchange, with their JSON.
///
/// Plain Dart: no Flutter, no `dart:io`, no engine. The capability packages
/// (`tom_media_capture`, `tom_media_extract`, `tom_media_transcribe`,
/// `tom_media_analysis`) declare interfaces over these values, and their
/// implementations produce and consume them.
library;

export 'package:tom_basics/utilities.dart'
    show TomCancellationSource, TomCancellationToken, TomOperationCancelled;

export 'src/agreement.dart';
export 'src/analysis.dart';
export 'src/audio.dart';
export 'src/capability.dart';
export 'src/errors.dart';
export 'src/frame.dart';
export 'src/info.dart';
export 'src/media_header.dart';
export 'src/music.dart';
export 'src/json.dart' show JsonMap, MediaJsonException;
export 'src/progress.dart';
export 'src/recording.dart';
export 'src/source.dart';
export 'src/transcript.dart';
