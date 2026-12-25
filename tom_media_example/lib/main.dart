/// The Tom media modules working together, the way an application uses
/// them: the application picks its implementations
/// ([ExampleChainPlatform], `chain_platform.dart`) and hands them to the
/// chain of `tom_media_demo_kit`, whose screen records a video or sound (or
/// takes the sample video), extracts its sound and a frame strip,
/// transcribes it with every engine the platform has side by side,
/// analyses it, shows waveform, spectrogram and transcript, and exports the
/// transcript as SRT and WebVTT.
///
/// `--dart-define=CHECK=true` runs the check of the whole chain instead;
/// `MIRROR` names a mirror of the models' release files (a browser needs
/// one), `THREADS` the engine's threads, `EXIT=true` ends the application
/// after the check (with 1 when it failed).
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_media_demo_kit/chain.dart';

import 'chain_platform.dart';
import 'platform.dart';

const bool _check = bool.fromEnvironment('CHECK');

void main() => runApp(const MediaExampleApp());

class MediaExampleApp extends StatelessWidget {
  const MediaExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    final ExampleChainPlatform platform =
        ExampleChainPlatform.fromEnvironment();
    return MaterialApp(
      title: 'Tom media',
      theme: ThemeData(colorSchemeSeed: Colors.indigo),
      home: _check
          ? ChainCheckScreen(
              platform: platform,
              settings: ChainCheckSettings.fromEnvironment(),
              onFinished: (bool passed) {
                if (const bool.fromEnvironment('EXIT')) exitApp(passed ? 0 : 1);
              },
            )
          : ChainScreen(platform: platform),
    );
  }
}
