/// The models of the sherpa-onnx analyzers.
library;

import 'package:tom_media_model_store/tom_media_model_store.dart';
import 'package:tom_media_sherpa/tom_media_sherpa.dart' show sileroVad;

/// The models the analyzers of this package run, as the sherpa-onnx
/// project publishes them in its GitHub releases, each with its size,
/// SHA-256 and licence; fetched with `tom_media_model_store`, from another
/// base URL (an application's mirror) where the store is given one.
///
/// | Model | For | Download | Licence |
/// | --- | --- | --- | --- |
/// | Silero VAD ([sileroVad], from `tom_media_sherpa`) | speech stretches | 0.6 MB | MIT |
/// | [speakerSegmentation], pyannote segmentation 3.0 (int8) | who speaks when: speech and changes | 7.0 MB (1.5 MB kept) | MIT |
/// | [speakerEmbedding], 3D-Speaker CAM++ | who speaks when: telling voices apart | 29.6 MB | Apache-2.0 |
/// | [cedMini], CED mini (int8) | sound events | 47.7 MB (10.5 MB kept) | Apache-2.0 |
abstract final class SherpaAnalysisModels {
  static final Uri _releases = Uri.parse(
    'https://github.com/k2-fsa/sherpa-onnx/releases/download/',
  );

  /// pyannote segmentation 3.0 as sherpa-onnx exports it (int8): where
  /// speech is and where its speaker changes.
  static final MediaModel speakerSegmentation = MediaModel(
    id: 'pyannote-segmentation-3-0',
    title: 'pyannote segmentation 3.0 (int8)',
    purpose: 'who speaks when: speech and speaker changes',
    baseUrl: _releases.resolve('speaker-segmentation-models/'),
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

  /// 3D-Speaker's CAM++ trained on VoxCeleb: a voice's embedding, which
  /// tells the speakers apart.
  static final MediaModel speakerEmbedding = MediaModel(
    id: '3dspeaker-campplus-en',
    title: '3D-Speaker CAM++ (English, VoxCeleb)',
    purpose: 'who speaks when: telling voices apart',
    // The release tag is spelled so by the sherpa-onnx project.
    baseUrl: _releases.resolve('speaker-recongition-models/'),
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

  /// CED mini (int8): the 527 sound classes of AudioSet.
  static final MediaModel cedMini = MediaModel(
    id: 'ced-mini-audio-tagging',
    title: 'CED mini (int8)',
    purpose: 'sound events: the 527 classes of AudioSet',
    baseUrl: _releases.resolve('audio-tagging-models/'),
    licence: 'Apache-2.0',
    licenceUrl: 'https://github.com/RicherMans/CED/blob/main/LICENSE',
    downloads: [
      ModelDownload.archive(
        'sherpa-onnx-ced-mini-audio-tagging-2024-04-19.tar.bz2',
        size: 47658399,
        sha256:
            'bec8bfa0af2c20ec3a9e7c6dd6c92d0fb6e96d6b25370ebe7a48e7283a60a02c',
        files: [
          ModelFile(
            'model.int8.onnx',
            size: 10451715,
            sha256:
                'ff29f39f9fbe637f72535160e9d006d61d872fdab0fce838672265b9b38cf946',
            member:
                'sherpa-onnx-ced-mini-audio-tagging-2024-04-19/model.int8.onnx',
          ),
          ModelFile(
            'class_labels_indices.csv',
            size: 14675,
            sha256:
                'cdd1049833c4b86127c2773ac0d14a2754b6a6d0d1798002ed5c66e699708429',
            member:
                'sherpa-onnx-ced-mini-audio-tagging-2024-04-19/'
                'class_labels_indices.csv',
          ),
        ],
      ),
    ],
  );

  /// Every model of the catalogue, Silero VAD first.
  static List<MediaModel> get all => [
    sileroVad,
    speakerSegmentation,
    speakerEmbedding,
    cedMini,
  ];
}
