import 'dart:math' as math;
import 'dart:typed_data';

import 'package:tom_media_transcribe/tom_media_transcribe.dart';

import '../fixtures.dart';

/// A speech fixture of the kit (`assets/speech/<name>.wav` beside its
/// reference text `<name>.txt`): FLEURS recordings, 16 kHz mono, with the
/// language they are spoken in.
///
/// The language is the fixture's, not the engine's: an engine whose
/// recognizer is made for one language (Apple's, Android's) is opened with
/// it, and an engine that detects the language can be told it.
final class SpeechFixture {
  const SpeechFixture(this.name, {required this.language});

  /// English, read clearly.
  static const SpeechFixture enClean = SpeechFixture(
    'en_clean',
    language: 'en-US',
  );

  /// [enClean]'s kind of recording with pink noise at 5 dB SNR.
  static const SpeechFixture enNoisy = SpeechFixture(
    'en_noisy',
    language: 'en-US',
  );

  /// Six FLEURS voices taking turns, each sentence read by someone else.
  static const SpeechFixture enTwo = SpeechFixture('en_two', language: 'en-US');

  /// [enTwo] with every other sentence 25 dB quieter: a voice detector
  /// finds its quiet sentences only with the level evened.
  static const SpeechFixture enUneven = SpeechFixture(
    'en_uneven',
    language: 'en-US',
  );

  /// German, read clearly.
  static const SpeechFixture deClean = SpeechFixture(
    'de_clean',
    language: 'de-DE',
  );

  /// [deClean]'s kind of recording with pink noise at 5 dB SNR.
  static const SpeechFixture deNoisy = SpeechFixture(
    'de_noisy',
    language: 'de-DE',
  );

  /// German voices taking turns.
  static const SpeechFixture deTwo = SpeechFixture('de_two', language: 'de-DE');

  /// Every speech fixture, in the order the checks run them.
  static const List<SpeechFixture> all = [
    enClean,
    enNoisy,
    enTwo,
    enUneven,
    deClean,
    deNoisy,
    deTwo,
  ];

  /// The fixture called [name]; throws an [ArgumentError] for a name the
  /// kit has no fixture of.
  static SpeechFixture named(String name) => all.firstWhere(
    (SpeechFixture f) => f.name == name,
    orElse: () => throw ArgumentError.value(name, 'name', 'no such fixture'),
  );

  /// The file name without its extension, e.g. `en_clean`.
  final String name;

  /// The language spoken, a BCP 47 tag such as `en-US`.
  final String language;

  /// The samples, 16 kHz mono ([PcmFormat.speech]), as floats in -1..1.
  Future<Float32List> samples() async =>
      _wavSamples(await DemoFixtures.load('speech/$name.wav'), name);

  /// What is said, as the reference a transcript's word error rate is
  /// measured against.
  Future<String> reference() => DemoFixtures.loadString('speech/$name.txt');

  @override
  String toString() => name;
}

/// [samples] (16 kHz mono) in chunks of one second, as an extractor or a
/// recorder gives them to a transcriber.
Stream<AudioChunk> speechChunks(Float32List samples) async* {
  const PcmFormat format = PcmFormat.speech;
  for (int at = 0; at < samples.length; at += format.sampleRate) {
    yield AudioChunk(
      format: format,
      samples: Float32List.sublistView(
        samples,
        at,
        math.min(samples.length, at + format.sampleRate),
      ),
      start: format.durationOf(at),
    );
  }
}

/// The 16-bit samples of a canonical WAV file: they follow the header of
/// its `data` chunk.
Float32List _wavSamples(ByteData wav, String name) {
  int at = 12;
  while (at + 8 <= wav.lengthInBytes) {
    final String id = String.fromCharCodes(
      wav.buffer.asUint8List(wav.offsetInBytes + at, 4),
    );
    final int size = wav.getUint32(at + 4, Endian.little);
    if (id == 'data') {
      final Float32List out = Float32List(size ~/ 2);
      for (int i = 0; i < out.length; i++) {
        out[i] = wav.getInt16(at + 8 + i * 2, Endian.little) / 32768;
      }
      return out;
    }
    at += 8 + size + (size & 1);
  }
  throw StateError('$name.wav has no data chunk');
}
