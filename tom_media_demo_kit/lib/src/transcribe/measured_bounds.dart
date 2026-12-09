/// The highest word error rate each engine is held to on each speech
/// fixture, in percent: the highest value measured for it in the design's
/// prototypes (§ 13.2 of the audio/video research) plus three points.
///
/// Measured figures, not engine code: they are here so that every host
/// holds an engine to the same bounds (an example and the demo application
/// alike), keyed by the name the host gives the engine (`whisper-base`,
/// `whisper-small`, `parakeet-v3` for sherpa-onnx's models, `apple` for
/// Apple's recognizer). An engine with no entry is run without a bound.
const Map<String, Map<String, int>> measuredWerBounds = {
  'whisper-base': {
    'en_clean': 9,
    'en_noisy': 14,
    'en_two': 17,
    'en_uneven': 17,
    'de_clean': 33,
    'de_noisy': 99,
    'de_two': 24,
  },
  'whisper-small': {
    'en_clean': 8,
    'en_noisy': 7,
    'en_two': 12,
    'en_uneven': 12,
    'de_clean': 14,
    'de_noisy': 30,
    'de_two': 19,
  },
  'parakeet-v3': {
    'en_clean': 7,
    'en_noisy': 10,
    'en_two': 22,
    'en_uneven': 22,
    'de_clean': 13,
    'de_noisy': 24,
    'de_two': 13,
  },
  'apple': {
    'en_clean': 14,
    'en_noisy': 31,
    'en_two': 21,
    'de_clean': 17,
    'de_noisy': 33,
    'de_two': 44,
  },
};
