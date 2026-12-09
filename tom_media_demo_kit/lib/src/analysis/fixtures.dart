/// The analysis fixtures (`assets/analysis/`): each FLAC beside a JSON with
/// its references.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:tom_media_analysis/tom_media_analysis.dart';

import '../fixtures.dart';

/// The analysis fixtures by name: the media probe's speech (FLEURS and
/// LibriSpeech, mono) and music (generated, mono), and two stereo ones.
/// Each `<name>.flac` has a `<name>.json` beside it with FFmpeg's loudness,
/// the marked speech stretches and the sentences with their speakers.
abstract final class AnalysisFixtures {
  /// Speech in English and German: clean, with noise, with two speakers.
  static const List<String> speech = [
    'en_clean',
    'en_noisy',
    'en_two',
    'en_dialogue',
    'de_clean',
    'de_noisy',
    'de_two',
  ];

  /// Generated music in three tempi and keys, and a 1 kHz tone.
  static const List<String> music = [
    'm090_a_minor',
    'm120_c_major',
    'm140_e_major',
    'tone_1k',
  ];

  /// Stereo: a tone, and speech left with music right.
  static const List<String> stereo = ['stereo_tone', 'stereo_split'];

  /// Every fixture, speech first.
  static const List<String> all = [...speech, ...music, ...stereo];

  /// The fixture's channels: two for the stereo ones, so their loudness is
  /// measured as stereo.
  static int channelsOf(String fixture) => stereo.contains(fixture) ? 2 : 1;

  /// The fixture's sound, as a source an extractor reads.
  static Future<MediaSource> source(String fixture) async {
    final ByteData data = await DemoFixtures.load('analysis/$fixture.flac');
    return MediaSource.bytes(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      name: '$fixture.flac',
    );
  }

  /// The fixture's references, as the JSON beside it holds them.
  static Future<Map<String, Object?>> truth(String fixture) async =>
      (jsonDecode(await DemoFixtures.loadString('analysis/$fixture.json'))
              as Map<Object?, Object?>)
          .cast<String, Object?>();

  /// Who reads each sentence of [truth] (the JSON of [AnalysisFixtures.truth]),
  /// as the turns a speaker analysis is held to.
  ///
  /// A sentence names its reader as `voice` (`fleurs:<file>`,
  /// `librispeech:<speaker>`) and a coarser label as `speaker`. For the
  /// LibriSpeech fixtures the two agree; for the FLEURS ones `speaker` is
  /// the reader's sex, so `en_two`'s six readers are two labels there.
  /// Held to the labels, a separation that finds the readers scores as if
  /// it had mixed them up (a DER of 0.55 where it is 0.20), so the reader
  /// comes first; `speaker` only where a sentence has no `voice`.
  static List<SpeakerTurn> speakerTurns(Map<String, Object?> truth) => [
    for (final Map<Object?, Object?> s
        in ((truth['sentences'] as List<Object?>?) ?? const [])
            .cast<Map<Object?, Object?>>())
      SpeakerTurn(
        span: TimeSpan(
          _seconds(s['start']! as num),
          _seconds(s['end']! as num),
        ),
        speaker: (s['voice'] ?? s['speaker'])! as String,
      ),
  ];
}

Duration _seconds(num seconds) =>
    Duration(microseconds: (seconds * 1e6).round());
