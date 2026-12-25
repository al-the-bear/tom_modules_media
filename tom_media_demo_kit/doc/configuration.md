# Configuration Reference

The configuration tom_media_demo_kit reads besides what its hosts pass.

## Compile-time defines

`ChainCheckSettings.fromEnvironment` reads these `--dart-define`s of the
application the kit is built into (the demo application or an example), so
an unattended run of the chain check can be set up from its build command.
A host that constructs `ChainCheckSettings` itself reads none of them.

| Define | Default | Meaning |
| --- | --- | --- |
| `MODELS` | `whisper-base-int8,parakeet-tdt-0.6b-v3-int8` | The ids of the models whose engines transcribe, comma-separated; engines of other models are left out. |
| `RECORD` | `false` | `true` records three seconds from the default microphone and puts them through extraction and analysis. |
| `PLATFORM_RECOGNIZERS` | `true` | Whether the engines without a model (Apple's and Android's recognizers) take part. They ask for the Speech Recognition permission, so a run where nobody can answer the dialog (an iOS simulator) sets it to `false`. |
