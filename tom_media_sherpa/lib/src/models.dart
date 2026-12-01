/// The voice activity detector's model, as `tom_media_model_store` fetches
/// it.
library;

import 'package:tom_media_model_store/tom_media_model_store.dart';

import 'engine.dart';
import 'speech.dart';

/// The release of sherpa-onnx the catalogue names its files from.
final Uri sherpaReleaseUrl = Uri.parse(
  'https://github.com/k2-fsa/sherpa-onnx/releases/download/asr-models/',
);

/// Silero VAD (MIT): finds stretches of speech; long sound is cut along
/// them for the recognizer.
final MediaModel sileroVad = MediaModel(
  id: 'silero-vad',
  title: 'Silero VAD',
  purpose: 'stretches of speech in sound',
  baseUrl: sherpaReleaseUrl,
  licence: 'MIT',
  licenceUrl: 'https://github.com/snakers4/silero-vad/blob/master/LICENSE',
  attribution:
      'Silero VAD, copyright (c) 2020-present Silero Team, MIT '
      'licence.',
  downloads: [
    ModelDownload.file(
      'silero_vad.onnx',
      size: 643854,
      sha256:
          '9e2449e1087496d8d4caba907f23e0bd3f78d91fa552479bb9c23ac09cbb1fd6',
    ),
  ],
);

/// A [SpeechStretcher] over Silero VAD's model [vad] (fetched with the model
/// store as [sileroVad]), on [engine].
Future<SpeechStretcher> openSpeechStretcher(
  SherpaEngine engine,
  LocalModel vad, {
  SherpaDetectorSettings settings = const SherpaDetectorSettings(),
  Duration margin = const Duration(milliseconds: 250),
  bool evenLevel = true,
}) async => SpeechStretcher(
  await engine.openDetector(vad.path('silero_vad.onnx'), settings: settings),
  margin: margin,
  evenLevel: evenLevel,
  maxSpeech: settings.maxSpeech,
);
