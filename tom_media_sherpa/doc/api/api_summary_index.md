# Tom Media Sherpa API Reference

The public API of `tom_media_sherpa`, one summary per module.

| Summary | Entry point | Holds |
| --- | --- | --- |
| [api_summary_sherpa.md](api_summary_sherpa.md) | `package:tom_media_sherpa/tom_media_sherpa.dart`, `package:tom_media_sherpa/testing.dart` | the engine, its recognizers and detectors, the speech stretches and the level evening, the detector's model, and the fake |

The entry point exports `tom_media_model` and the model store's
`LocalModel`, `MediaModel` and `ModelLicence`; their summaries are in those
packages. The isolate and the worker are registered by Flutter, not
imported. The guide is [../sherpa_guide.md](../sherpa_guide.md).
