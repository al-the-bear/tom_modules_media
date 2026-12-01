/// The speech models of the first version, as the model store fetches them:
/// the `asr-models` release of sherpa-onnx, each archive's size and SHA-256,
/// and of each file kept from it.
library;

import 'package:tom_media_model_store/tom_media_model_store.dart';
import 'package:tom_media_sherpa/tom_media_sherpa.dart';

/// The speech models a [SherpaTranscriber] opens.
abstract final class SherpaSpeechModels {
  /// NVIDIA Parakeet TDT 0.6b v3, int8 (CC-BY-4.0): English and 24 more
  /// European languages, the most accurate model a phone still carries,
  /// with word times. 487 MB to download, 671 MB on disk.
  static final MediaModel parakeetV3 = MediaModel(
    id: 'parakeet-tdt-0.6b-v3-int8',
    title: 'NVIDIA Parakeet TDT 0.6B v3 (int8)',
    purpose: 'transcript: English and 24 European languages, word times',
    baseUrl: sherpaReleaseUrl,
    licence: 'CC-BY-4.0',
    licenceUrl: 'https://creativecommons.org/licenses/by/4.0/',
    attribution:
        'Parakeet TDT 0.6B v3 by NVIDIA, licensed under CC BY 4.0 '
        '(https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3); converted '
        'to ONNX and quantized to int8 by the sherpa-onnx project '
        '(https://github.com/k2-fsa/sherpa-onnx).',
    downloads: [
      ModelDownload.archive(
        'sherpa-onnx-nemo-parakeet-tdt-0.6b-v3-int8.tar.bz2',
        size: 487211443,
        sha256:
            '1495e91b59d7fc53ddca91f3431758ec99f8fa253fdb0e1e851be0f72b14b0f9',
        files: [
          _member(
            'sherpa-onnx-nemo-parakeet-tdt-0.6b-v3-int8',
            'encoder.int8.onnx',
            652282294,
            '1afbe69c1ffdabee94755f42e4daf1d93549131a3da11356bda84fcef0f2c479',
          ),
          _member(
            'sherpa-onnx-nemo-parakeet-tdt-0.6b-v3-int8',
            'decoder.int8.onnx',
            11845274,
            '0222a86147299d4dee90edf95b6d13827edb42ad8b7c9cf0b2582f030937c0b5',
          ),
          _member(
            'sherpa-onnx-nemo-parakeet-tdt-0.6b-v3-int8',
            'joiner.int8.onnx',
            6355277,
            'cbd02f3696e9944970111fb439d9c3fd365a80374565f13f2b9c7007d253fc98',
          ),
          _member(
            'sherpa-onnx-nemo-parakeet-tdt-0.6b-v3-int8',
            'tokens.txt',
            93939,
            'd58544679ea4bc6ac563d1f545eb7d474bd6cfa467f0a6e2c1dc1c7d37e3c35d',
          ),
        ],
      ),
    ],
  );

  /// OpenAI Whisper base, int8 (MIT): 99 languages, detected. 208 MB to
  /// download, 161 MB on disk.
  static final MediaModel whisperBase = _whisper(
    'base',
    archiveSize: 207557382,
    archiveSha:
        '911b2083efd7c0dca2ac3b358b75222660dc09fb716d64fbfc417ba6c99ff3de',
    encoder: (
      29120534,
      '0b8fb1304b6109976038efff5ace81720e00386f3ff6b54ee8c75291ca0a1e11',
    ),
    decoder: (
      130672026,
      '9759d217388a01b3a4c7c15533201067b48ae819c4daafc8624e64b9409dc02d',
    ),
  );

  /// OpenAI Whisper small, int8 (MIT): 99 languages, detected; more
  /// accurate than base at three times its work. 639 MB to download,
  /// 375 MB on disk.
  static final MediaModel whisperSmall = _whisper(
    'small',
    archiveSize: 639387718,
    archiveSha:
        '486a46afbb7ba798507190ffe02fea2dd726049af212e774537efac6afb210a6',
    encoder: (
      112442483,
      '4cbe7b22fa9026b843b60a68640c747de05bafb1a11b57edc0e66c232d9f33a9',
    ),
    decoder: (
      262226114,
      'acad50b5c782696e91b55914cc5ab4f756f1532f76e22aa6fc615f39fb69a8ee',
    ),
  );

  /// Every speech model of the catalogue.
  static List<MediaModel> get all => [parakeetV3, whisperBase, whisperSmall];

  /// The 25 languages Parakeet v3 transcribes (it reports none).
  static const List<String> parakeetLanguages = [
    'bg', 'hr', 'cs', 'da', 'nl', 'en', 'et', 'fi', 'fr', 'de', 'el', 'hu', //
    'it', 'lv', 'lt', 'mt', 'pl', 'pt', 'ro', 'sk', 'sl', 'es', 'sv', 'ru',
    'uk',
  ];

  /// How the engine opens [model]'s files; null for a model that is not a
  /// speech model of this catalogue.
  static SherpaRecognizerModel? recognizerOf(LocalModel model) {
    final String id = model.model.id;
    if (id == parakeetV3.id) {
      return SherpaRecognizerModel.transducer(
        name: 'parakeet-v3',
        encoder: model.path('encoder.int8.onnx'),
        decoder: model.path('decoder.int8.onnx'),
        joiner: model.path('joiner.int8.onnx'),
        tokens: model.path('tokens.txt'),
      );
    }
    for (final String size in ['base', 'small']) {
      if (id == 'whisper-$size-int8') {
        return SherpaRecognizerModel.whisper(
          name: 'whisper-$size',
          encoder: model.path('$size-encoder.int8.onnx'),
          decoder: model.path('$size-decoder.int8.onnx'),
          tokens: model.path('$size-tokens.txt'),
        );
      }
    }
    return null;
  }

  static MediaModel _whisper(
    String size, {
    required int archiveSize,
    required String archiveSha,
    required (int, String) encoder,
    required (int, String) decoder,
  }) {
    final String folder = 'sherpa-onnx-whisper-$size';
    return MediaModel(
      id: 'whisper-$size-int8',
      title: 'OpenAI Whisper $size (int8)',
      purpose: 'transcript: 99 languages, detected',
      baseUrl: sherpaReleaseUrl,
      licence: 'MIT',
      licenceUrl: 'https://github.com/openai/whisper/blob/main/LICENSE',
      attribution:
          'Whisper by OpenAI, MIT licence; exported to ONNX and quantized '
          'to int8 by the sherpa-onnx project '
          '(https://github.com/k2-fsa/sherpa-onnx).',
      downloads: [
        ModelDownload.archive(
          '$folder.tar.bz2',
          size: archiveSize,
          sha256: archiveSha,
          files: [
            _member(folder, '$size-encoder.int8.onnx', encoder.$1, encoder.$2),
            _member(folder, '$size-decoder.int8.onnx', decoder.$1, decoder.$2),
            // The same tokens for every Whisper size.
            _member(
              folder,
              '$size-tokens.txt',
              816730,
              'b34b360dbb493e781e479794586d661700670d65564001f23024971d1f2fa126',
            ),
          ],
        ),
      ],
    );
  }

  static ModelFile _member(
    String folder,
    String name,
    int size,
    String sha256,
  ) => ModelFile(name, size: size, sha256: sha256, member: '$folder/$name');
}
