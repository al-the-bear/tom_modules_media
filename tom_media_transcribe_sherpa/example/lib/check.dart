/// The check: the speech fixtures through every model chosen, each
/// transcript's word error rate held to its bound from the measurements of
/// the design (§ 13.2 of the audio/video research, the highest measured
/// value plus three points).
library;

import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:tom_media_model_store/tom_media_model_store.dart'
    show ModelDownload, ModelFile;
import 'package:tom_media_sherpa/tom_media_sherpa.dart'
    show SherpaDiarizer, SherpaTurn;
import 'package:tom_media_transcribe_sherpa/tom_media_transcribe_sherpa.dart';

import 'store.dart';

/// The fixtures (`assets/speech/`): FLEURS recordings, 16 kHz mono.
/// `en_uneven` is `en_two` with every other sentence 25 dB quieter, so the
/// voice detector finds its quiet sentences only with the level evened.
const List<String> fixtures = [
  'en_clean',
  'en_noisy',
  'en_two',
  'en_uneven',
  'de_clean',
  'de_noisy',
  'de_two',
];

/// The highest word error rate allowed, per model and fixture, in percent.
const Map<String, Map<String, int>> werBounds = {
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
};

/// The models by the name a transcript gives them.
final Map<String, MediaModel> modelsByName = {
  'whisper-base': SherpaSpeechModels.whisperBase,
  'whisper-small': SherpaSpeechModels.whisperSmall,
  'parakeet-v3': SherpaSpeechModels.parakeetV3,
};

/// Speaker separation's models (pyannote segmentation 3.0, MIT; 3D-Speaker
/// CAM++, Apache-2.0), for the check's speaker step. Their catalogue
/// belongs to `tom_media_analysis_sherpa`; the check names them itself.
final MediaModel speakerSegmentation = MediaModel(
  id: 'pyannote-segmentation-3-0',
  title: 'pyannote segmentation 3.0 (int8)',
  purpose: 'who speaks when: speech and speaker changes',
  baseUrl: Uri.parse(
    'https://github.com/k2-fsa/sherpa-onnx/releases/download/'
    'speaker-segmentation-models/',
  ),
  licence: 'MIT',
  licenceUrl: 'https://huggingface.co/pyannote/segmentation-3.0',
  downloads: [
    ModelDownload.archive(
      'sherpa-onnx-pyannote-segmentation-3-0.tar.bz2',
      size: 6958444,
      sha256:
          '24615ee884c897d9d2ba09bb4d30da6bb1b15e685065962db5b02e76e4996488',
      files: [
        ModelFile(
          'model.int8.onnx',
          size: 1540506,
          sha256:
              'd582f4b4c6b48205de7e0643c57df0df5615a3c176189be3fc461e9d18827b5d',
          member: 'sherpa-onnx-pyannote-segmentation-3-0/model.int8.onnx',
        ),
      ],
    ),
  ],
);

final MediaModel speakerEmbedding = MediaModel(
  id: '3dspeaker-campplus-en',
  title: '3D-Speaker CAM++ (English, VoxCeleb)',
  purpose: 'who speaks when: telling voices apart',
  baseUrl: Uri.parse(
    'https://github.com/k2-fsa/sherpa-onnx/releases/download/'
    'speaker-recongition-models/',
  ),
  licence: 'Apache-2.0',
  licenceUrl: 'https://github.com/modelscope/3D-Speaker/blob/main/LICENSE',
  downloads: [
    ModelDownload.file(
      '3dspeaker_speech_campplus_sv_en_voxceleb_16k.onnx',
      size: 29596979,
      sha256:
          '98daf9bcf1c8abf3db374fec4c27a5eda7c58705bb3f180d057b085a72a88bb5',
    ),
  ],
);

/// A fixture's samples, in chunks of one second as an extractor gives them.
Future<Float32List> fixtureSamples(String name) async {
  final ByteData wav = await rootBundle.load('assets/speech/$name.wav');
  // A canonical WAV: the samples follow the `data` chunk's header.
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

Stream<AudioChunk> chunked(Float32List samples) async* {
  for (int at = 0; at < samples.length; at += 16000) {
    yield AudioChunk(
      format: PcmFormat.speech,
      samples: Float32List.sublistView(
        samples,
        at,
        math.min(samples.length, at + 16000),
      ),
      start: PcmFormat.speech.durationOf(at),
    );
  }
}

/// The words of a text for comparing: lower case, letters and digits only.
List<String> normalizedWords(String text) => text
    .toLowerCase()
    .replaceAll(RegExp(r"[^\p{L}\p{N}']+", unicode: true), ' ')
    .replaceAll(RegExp(r"(^|\s)'|'(\s|$)"), ' ')
    .split(RegExp(r'\s+'))
    .where((String w) => w.isNotEmpty)
    .toList();

/// Word error rate: substitutions, deletions and insertions over the words
/// of the reference.
double wordErrorRate(String reference, String hypothesis) {
  final List<String> r = normalizedWords(reference);
  final List<String> h = normalizedWords(hypothesis);
  List<int> previous = List<int>.generate(h.length + 1, (int i) => i);
  for (int i = 1; i <= r.length; i++) {
    final List<int> current = List<int>.filled(h.length + 1, 0)..[0] = i;
    for (int j = 1; j <= h.length; j++) {
      current[j] = math.min(
        math.min(previous[j] + 1, current[j - 1] + 1),
        previous[j - 1] + (r[i - 1] == h[j - 1] ? 0 : 1),
      );
    }
    previous = current;
  }
  return r.isEmpty ? 0 : previous[h.length] / r.length;
}

final class TranscriptCheck {
  final Map<String, Object?> report = {};
  final List<String> failures = [];
}

/// Fetches Silero VAD and every model of [models] (names of [werBounds])
/// into the platform's store (from [mirror] where given), transcribes every
/// fixture with each, and holds each word error rate to its bound.
/// [log] is told each result as it comes.
Future<TranscriptCheck> runTranscriptCheck({
  required List<String> models,
  Uri? mirror,
  bool speakers = false,
  int threads = 4,
  void Function(String line)? log,
}) async {
  final TranscriptCheck check = TranscriptCheck();
  final MediaModelStore store = await exampleModelStore(mirror: mirror);
  final Stopwatch clock = Stopwatch()..start();
  final LocalModel vad = await store.fetch(sileroVad);
  final SherpaEngine engine = await SherpaEngine.start(threads: threads);
  check.report['engine'] = engine.runsIn;
  check.report['threads'] = engine.threads;
  for (final String name in models) {
    final MediaModel? model = modelsByName[name];
    if (model == null) {
      check.failures.add('$name: no such model');
      continue;
    }
    clock.reset();
    final LocalModel local = await store.fetch(
      model,
      onProgress: (ModelProgress p) {
        if (p.received == p.total) log?.call('$name fetched');
      },
    );
    final int fetchMs = clock.elapsedMilliseconds;
    clock.reset();
    final SherpaTranscriber transcriber = await SherpaTranscriber.open(
      local,
      vad: vad,
      engine: engine,
    );
    final int loadMs = clock.elapsedMilliseconds;
    final Map<String, Object?> results = {'fetchMs': fetchMs, 'loadMs': loadMs};
    for (final String fixture in fixtures) {
      final Float32List samples = await fixtureSamples(fixture);
      final String reference = await rootBundle.loadString(
        'assets/speech/$fixture.txt',
      );
      clock.reset();
      final MediaTranscript transcript = await transcriber.transcribe(
        chunked(samples),
      );
      final double seconds = samples.length / 16000;
      final double wer = wordErrorRate(reference, transcript.toText());
      final int bound = werBounds[name]![fixture]!;
      final Map<String, Object?> result = {
        'wer': (wer * 1000).round() / 10,
        'bound': bound,
        'rtf': (clock.elapsedMilliseconds / 1000 / seconds * 100).round() / 100,
        'segments': transcript.segments.length,
        'words': transcript.segments.fold<int>(
          0,
          (int n, TranscriptSegment s) => n + s.words.length,
        ),
        'language': transcript.language,
      };
      results[fixture] = result;
      log?.call('$name $fixture $result');
      if (wer * 100 > bound) {
        check.failures.add(
          '$name $fixture: WER ${result['wer']} % above $bound %',
        );
      }
      if (transcript.segments.isEmpty) {
        check.failures.add('$name $fixture: no segments');
      }
    }
    if (name.startsWith('whisper')) {
      // Told the language: Whisper base takes noisy German for French when
      // it detects the language itself.
      final MediaTranscript told = await transcriber.transcribe(
        chunked(await fixtureSamples('de_noisy')),
        language: 'de-DE',
      );
      final double wer = wordErrorRate(
        await rootBundle.loadString('assets/speech/de_noisy.txt'),
        told.toText(),
      );
      final int bound = werBounds[name]!['de_noisy']!;
      results['de_noisy told de'] = {
        'wer': (wer * 1000).round() / 10,
        'bound': bound,
        'language': told.language,
      };
      log?.call('$name de_noisy told de ${results['de_noisy told de']}');
      if (told.language != 'de' || wer * 100 > bound) {
        check.failures.add(
          '$name de_noisy told de: ${results['de_noisy told de']}',
        );
      }
    }
    if (name == 'parakeet-v3' &&
        results.values.whereType<Map>().every((m) => m['words'] == 0)) {
      check.failures.add('parakeet-v3 gave no word times');
    }
    check.report[name] = results;
    await transcriber.dispose();
  }
  if (speakers) {
    // `en_two`: six FLEURS voices, each sentence read by someone else.
    final LocalModel segmentation = await store.fetch(speakerSegmentation);
    final LocalModel embedding = await store.fetch(speakerEmbedding);
    final SherpaDiarizer diarizer = await engine.openDiarizer(
      segmentation: segmentation.path('model.int8.onnx'),
      embedding: embedding.path(
        '3dspeaker_speech_campplus_sv_en_voxceleb_16k.onnx',
      ),
    );
    final List<SherpaTurn> turns = await diarizer.diarize(
      await fixtureSamples('en_two'),
    );
    await diarizer.close();
    final int voices = {for (final SherpaTurn t in turns) t.speaker}.length;
    check.report['speakers'] = {'turns': turns.length, 'voices': voices};
    log?.call('speakers en_two ${check.report['speakers']}');
    if (turns.length < 6 || voices < 2) {
      check.failures.add('speakers en_two: ${check.report['speakers']}');
    }
  }
  final List<ModelLicence> licences = await store.licences();
  check.report['licences'] = [for (final ModelLicence l in licences) l.id];
  await engine.dispose();
  return check;
}
