/// Transcripts with Android's speech recognizer over a file, on the device.
///
/// The screen asks whether the on-device recognizer can take English and
/// German here, and transcribes an English fixture where it can. With
/// `--dart-define=CHECK=true` it prints `ANDROID_CHECK {json}`: each
/// locale's capability and, where available, the transcript; where not,
/// that a transcript is refused with the same reason.
///
/// The screen and the check are `tom_media_demo_kit`'s; this example gives
/// them Android's recognizer ([openAndroid]).
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_media_demo_kit/transcribe.dart';
import 'package:tom_media_transcribe_android/tom_media_transcribe_android.dart';
import 'package:tom_media_demo_kit/tom_media_demo_kit.dart' show demoCheckLines;

const bool _check = bool.fromEnvironment('CHECK');

const List<String> locales = ['en-US', 'de-DE'];

/// Android's recognizer for the language asked about.
Future<MediaTranscriber> openAndroid(TranscriberSetup setup) async =>
    AndroidTranscriber(locale: setup.language ?? 'en-US');

void main() => runApp(const AndroidExampleApp());

class AndroidExampleApp extends StatelessWidget {
  const AndroidExampleApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Android transcript',
    theme: ThemeData(colorSchemeSeed: Colors.green),
    home: Scaffold(
      appBar: AppBar(title: const Text('Android transcript')),
      body: LanguageAvailabilityList(
        open: openAndroid,
        languages: locales,
        onDone: (result) {
          if (_check) {
            demoCheckLines(
              'ANDROID_CHECK',
              result,
              failuresLine: false,
            ).forEach(debugPrint);
          }
        },
      ),
    ),
  );
}
