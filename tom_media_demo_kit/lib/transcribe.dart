/// The transcription screens and checks, over the transcriber interface of
/// `tom_media_transcribe` (and the speaker analyzer of `tom_media_analysis`)
/// only: the host passes in the engines it has as [NamedTranscriber]s,
/// each with the word error rates its engine is held to.
///
/// - [SpeechFixture], [speechChunks]: the FLEURS speech fixtures as a
///   transcriber takes them.
/// - [transcribeFixture]: one fixture's transcript, word error rate and
///   time taken.
/// - [runTranscriptionCheck]: every fixture through every transcriber, each
///   word error rate held to its bound, with an optional
///   [SpeakerSeparationCheck].
/// - [runAvailabilityCheck]: whether a platform recognizer takes each
///   language here and keeps its word.
/// - [FixtureTranscriptionPanel], [LanguageAvailabilityList]: the screens'
///   bodies.
library;

import 'src/transcribe/availability_check.dart';
import 'src/transcribe/fixture_transcription.dart';
import 'src/transcribe/fixture_transcription_panel.dart';
import 'src/transcribe/language_availability_list.dart';
import 'src/transcribe/named_transcriber.dart';
import 'src/transcribe/speech_fixture.dart';
import 'src/transcribe/transcription_check.dart';

export 'src/transcribe/availability_check.dart';
export 'src/transcribe/fixture_transcription.dart';
export 'src/transcribe/fixture_transcription_panel.dart';
export 'src/transcribe/language_availability_list.dart';
export 'src/transcribe/measured_bounds.dart';
export 'src/transcribe/named_transcriber.dart';
export 'src/transcribe/speech_fixture.dart';
export 'src/transcribe/transcription_check.dart';
