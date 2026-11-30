/// The transcript API: what an application transcribes through, whichever
/// engine stands behind it.
///
/// Interfaces and descriptions only. The engines are packages of their own
/// (`tom_media_transcribe_sherpa`, `tom_media_transcribe_apple`,
/// `tom_media_transcribe_android`); `testing.dart` has a fake.
library;

export 'package:tom_media_model/tom_media_model.dart';

export 'src/transcriber.dart';
