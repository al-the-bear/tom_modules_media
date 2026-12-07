# Tom Media Analysis Sherpa API Reference

The public API of `tom_media_analysis_sherpa`, one summary per module.

| Summary | Entry point | Holds |
| --- | --- | --- |
| [api_summary_analysis_sherpa.md](api_summary_analysis_sherpa.md) | `package:tom_media_analysis_sherpa/tom_media_analysis_sherpa.dart` | the three analyzers and the catalogue of their models |

The interfaces (`MediaSpeechDetector`, `MediaSpeakerAnalyzer`,
`MediaSoundEventAnalyzer`) are `tom_media_analysis`'s, the values
(`TimeSpan`, `SpeakerTurn`, `SoundEvent`, `MediaTranscript`) are
`tom_media_model`'s, the engine `tom_media_sherpa`'s and the store
`tom_media_model_store`'s; the entry point exports what an application
needs of them, and their summaries are in those packages. The guide is
[../analysis_sherpa_guide.md](../analysis_sherpa_guide.md).
