/// The by-hand runs of the audiovideo group (`audiovideohand1`–`7` of the
/// webwork quest) as guided pages: each DO step of a run as a checklist
/// item. A step the app does opens its check or screen; a step only the
/// person can see asks what happened.
library;

/// What a guided step is.
enum StepKind {
  /// Runs a check of the catalogue ([GuidedStep.target] is its id).
  check,

  /// Opens an entry of the demo ([GuidedStep.target] is its title).
  open,

  /// Something only the person sees: a permission dialog, an incoming call,
  /// an unplugged device. Asks what happened.
  observe,

  /// Something done outside the app (installing packages, a system
  /// setting, a browser); the person notes the outcome.
  instruct,
}

final class GuidedStep {
  const GuidedStep(
    this.id,
    this.kind,
    this.text, {
    this.target,
    this.recording = false,
  });

  /// Unique in the run; with the run's id it keys the person's notes.
  final String id;
  final StepKind kind;
  final String text;

  /// The check id or the entry title the step opens.
  final String? target;

  /// Whether the step is about a recording: then it asks whether the
  /// recording went on, paused or ended, and whether its file plays.
  final bool recording;
}

final class GuidedRun {
  const GuidedRun({
    required this.id,
    required this.title,
    required this.where,
    required this.steps,
  });

  /// The by-hand todo's id in the webwork quest.
  final String id;
  final String title;

  /// The device or system it is for.
  final String where;
  final List<GuidedStep> steps;

  /// The id of step [step] in the session.
  String keyOf(GuidedStep step) => '$id/${step.id}';
}

const GuidedStep _report = GuidedStep(
  'report',
  StepKind.open,
  'Save or share the report (Report) and hand it to an agent, who writes it '
      'into the research document under *Unmeasured, by hand*.',
  target: 'Report',
);

/// The interruptions of a phone, each while recording sound and again while
/// recording video.
List<GuidedStep> _interruptions(String home) => [
  for (final (String id, String what) in [
    (
      'home',
      'Press $home for 20 s (the app goes to the background) and come back',
    ),
    ('lock', 'Lock the screen for 20 s'),
    ('call', 'Have the phone called, and decline'),
    ('headset', 'Plug in or connect a headset'),
  ])
    for (final (String medium, String entry) in [
      ('audio', 'Record'),
      ('video', 'Camera'),
    ])
      GuidedStep(
        '$id-$medium',
        StepKind.observe,
        '$what while recording $medium ($entry).',
        target: entry,
        recording: true,
      ),
];

/// Every by-hand run, in the order of the todos.
final List<GuidedRun> guidedRuns = [
  GuidedRun(
    id: 'audiovideohand1',
    title: 'Recording on a real iPhone or iPad',
    where: 'iPhone or iPad',
    steps: [
      const GuidedStep(
        'record-check',
        StepKind.check,
        'Run the recording check.',
        target: 'record',
      ),
      const GuidedStep(
        'mic-permission',
        StepKind.observe,
        'The first recording asks for the microphone (Record): note what the '
            'dialog says and what the screen shows.',
        target: 'Record',
      ),
      const GuidedStep(
        'mic-refused',
        StepKind.observe,
        'Refuse it in Settings > Privacy & Security > Microphone and open the '
            'app again: what does it report? Then allow it again.',
        target: 'Record',
      ),
      const GuidedStep(
        'formats',
        StepKind.observe,
        'Record one minute in each format offered (Record); note the file '
            'sizes shown and whether the level meter follows your voice.',
        target: 'Record',
        recording: true,
      ),
      const GuidedStep(
        'camera-check',
        StepKind.check,
        'Run the camera check.',
        target: 'camera',
      ),
      const GuidedStep(
        'camera-permission',
        StepKind.observe,
        'The camera permission the same way: the dialog, a refusal in '
            'Settings, allowing it again (Camera).',
        target: 'Camera',
      ),
      const GuidedStep(
        'cameras',
        StepKind.observe,
        'Record one minute with the back and one with the front camera, with '
            'sound; note the sizes, and whether the preview stays live while '
            'recording.',
        target: 'Camera',
        recording: true,
      ),
      ..._interruptions('Home'),
      const GuidedStep(
        'hour-audio',
        StepKind.observe,
        'Record an hour of sound (Record; screen on, plugged in): press '
            'record, stop after an hour. Note its size and whether it plays.',
        target: 'Record',
        recording: true,
      ),
      const GuidedStep(
        'hour-video',
        StepKind.observe,
        'If storage allows, an hour of video (Camera); its size and whether '
            'it plays.',
        target: 'Camera',
        recording: true,
      ),
      const GuidedStep(
        'chain',
        StepKind.open,
        'The whole chain once: Record video 30 s, then extract, transcribe, '
            'analyse; note anything that fails.',
        target: 'Whole chain',
      ),
      _report,
    ],
  ),
  GuidedRun(
    id: 'audiovideohand2',
    title: 'Recording on a real Android phone',
    where: 'Android phone',
    steps: [
      const GuidedStep(
        'record-check',
        StepKind.check,
        'Run the recording check.',
        target: 'record',
      ),
      const GuidedStep(
        'mic-refused-once',
        StepKind.observe,
        "The first recording asks for the microphone (Record). Tap Don't "
            'allow once: what does the screen report?',
        target: 'Record',
      ),
      const GuidedStep(
        'mic-asked-again',
        StepKind.observe,
        'Try again: is it asked again? Refuse a second time (Android then '
            'stops asking) and allow it in the system settings.',
        target: 'Record',
      ),
      const GuidedStep(
        'mic-revoked',
        StepKind.observe,
        'Revoke the microphone in the settings while the app is open: what '
            'does the screen show?',
        target: 'Record',
      ),
      const GuidedStep(
        'formats',
        StepKind.observe,
        'Record one minute in each format offered (AAC-LC, Opus, FLAC, WAV); '
            'note the sizes; watch the level meter.',
        target: 'Record',
        recording: true,
      ),
      const GuidedStep(
        'camera-check',
        StepKind.check,
        'Run the camera check.',
        target: 'camera',
      ),
      const GuidedStep(
        'camera-permission',
        StepKind.observe,
        'The camera permission the same way: refused once, twice, allowed in '
            'the settings, revoked while open (Camera).',
        target: 'Camera',
      ),
      const GuidedStep(
        'cameras',
        StepKind.observe,
        'One minute with the back and the front camera with sound; the sizes; '
            'the preview stays live while recording.',
        target: 'Camera',
        recording: true,
      ),
      ..._interruptions('Home'),
      const GuidedStep(
        'hour-audio',
        StepKind.observe,
        'Record an hour of sound (screen on, plugged in); its size and whether '
            'it plays.',
        target: 'Record',
        recording: true,
      ),
      const GuidedStep(
        'chain',
        StepKind.open,
        'The whole chain once: Record video 30 s, then extract, transcribe, '
            'analyse; note anything that fails.',
        target: 'Whole chain',
      ),
      _report,
    ],
  ),
  const GuidedRun(
    id: 'audiovideohand3',
    title: 'Recording on a Linux desktop with a camera and a microphone',
    where: 'Linux desktop or laptop (bomber, any Ubuntu desktop)',
    steps: [
      GuidedStep(
        'install',
        StepKind.instruct,
        'Install what the release needs (README, Linux packages): sudo apt '
            'install gstreamer1.0-plugins-base gstreamer1.0-plugins-good '
            'gstreamer1.0-libav gstreamer1.0-plugins-bad ffmpeg '
            'pulseaudio-utils; then unpack the release tarball and start '
            './tom_media_demo/tom_media_demo.',
      ),
      GuidedStep(
        'camera-check',
        StepKind.check,
        'Run the camera check (a 3-second video with sound).',
        target: 'camera',
      ),
      GuidedStep(
        'record-check',
        StepKind.check,
        'Run the recording check.',
        target: 'record',
      ),
      GuidedStep(
        'devices',
        StepKind.observe,
        'The device lists with a second microphone or camera plugged in '
            '(Record, Camera).',
        target: 'Record',
      ),
      GuidedStep(
        'level',
        StepKind.observe,
        'The level meter with a voice (Record).',
        target: 'Record',
      ),
      GuidedStep(
        'preview-minute',
        StepKind.observe,
        'The camera preview; one minute of video with sound: its size, and '
            'its codecs (ffprobe on the file, in '
            '~/.local/share/dev.tom.media.tom_media_demo/recordings/).',
        target: 'Camera',
        recording: true,
      ),
      GuidedStep(
        'unplug-mic',
        StepKind.observe,
        'Unplug the USB microphone while recording: what the screen shows, '
            'whether the file is usable.',
        target: 'Record',
        recording: true,
      ),
      GuidedStep(
        'unplug-camera',
        StepKind.observe,
        'Unplug the USB camera while recording: what the screen shows, '
            'whether the file is usable.',
        target: 'Camera',
        recording: true,
      ),
      GuidedStep(
        'permission',
        StepKind.observe,
        'Whether a desktop permission dialog appears (Flatpak or a portal), '
            'or none.',
      ),
      GuidedStep(
        'hour-video',
        StepKind.observe,
        'An hour of video (Camera): press record, stop after an hour; its '
            'size and whether it plays.',
        target: 'Camera',
        recording: true,
      ),
      GuidedStep(
        'chain',
        StepKind.open,
        'The whole chain: Record video 30 s, then extract, transcribe, '
            'analyse.',
        target: 'Whole chain',
      ),
      _report,
    ],
  ),
  const GuidedRun(
    id: 'audiovideohand4',
    title:
        'Permission dialogs and unplugged devices on macOS, Windows and '
        'in a browser',
    where:
        'macOS (mbp), Windows (legiondary01 at its desk), Chrome, Safari, '
        'Firefox',
    steps: [
      GuidedStep(
        'mac-reset',
        StepKind.instruct,
        'macOS: install the demo from the release zip (README) and start it '
            'from Finder, after tccutil reset Microphone '
            'dev.tom.media.tomMediaDemo and tccutil reset Camera '
            'dev.tom.media.tomMediaDemo in a terminal.',
      ),
      GuidedStep(
        'mac-mic',
        StepKind.observe,
        "macOS: note the microphone dialog; click Don't Allow (what does the "
            'screen show? is it asked again on the next start?); allow it in '
            'System Settings > Privacy & Security; revoke it there while the app '
            'runs.',
        target: 'Record',
      ),
      GuidedStep(
        'mac-camera',
        StepKind.observe,
        'macOS: the same for the camera.',
        target: 'Camera',
      ),
      GuidedStep(
        'mac-devices',
        StepKind.observe,
        'macOS: with a USB or Bluetooth microphone and an external camera '
            'connected, both appear in the device lists.',
        target: 'Record',
      ),
      GuidedStep(
        'mac-unplug',
        StepKind.observe,
        'macOS: unplug each while recording: what the screen shows, whether '
            'the file is usable; switch the input in System Settings while '
            'recording.',
        target: 'Record',
        recording: true,
      ),
      GuidedStep(
        'win-off',
        StepKind.observe,
        "Windows: Settings > Privacy & security > Microphone, turn Let "
            'desktop apps access your microphone off, start the demo (the '
            'release zip): what does the screen show? The same for the camera; '
            'turn both on again.',
        target: 'Record',
      ),
      GuidedStep(
        'win-level',
        StepKind.observe,
        'Windows: speak into the microphone and watch the level meter.',
        target: 'Record',
      ),
      GuidedStep(
        'win-unplug',
        StepKind.observe,
        'Windows: unplug a USB microphone or camera while recording.',
        target: 'Record',
        recording: true,
      ),
      GuidedStep(
        'chrome',
        StepKind.observe,
        'Chrome: start the demo in it from a terminal (cd '
            'tom_ai/modules_media/tom_media_demo, flutter run -d chrome). '
            "The browser's permission prompt; block it once (what does the "
            'screen show?), reset it in the site settings; record a minute of '
            'sound in each format offered and a minute of video, note sizes.',
        target: 'Record',
        recording: true,
      ),
      GuidedStep(
        'safari-firefox',
        StepKind.observe,
        'Safari and Firefox: the same (flutter run -d web-server in '
            'tom_media_demo, then open the address shown), and what each '
            'offers.',
        target: 'Record',
      ),
      _report,
    ],
  ),
  const GuidedRun(
    id: 'audiovideohand5',
    title:
        'Extraction on real phones, a Linux desktop, a stock Windows and '
        'other browsers',
    where:
        'iPhone or iPad, Android phone, Linux desktop, Windows without '
        'the HEVC extension, Safari, Firefox',
    steps: [
      GuidedStep(
        'extract-check',
        StepKind.check,
        'Run the extraction check over the fixtures.',
        target: 'extract',
      ),
      GuidedStep(
        'record-video',
        StepKind.observe,
        'Whole chain: Record video 30 s; note the facts under Extraction, '
            'whether the frames are upright, and whether the frame strip matches '
            'the moments.',
        target: 'Whole chain',
      ),
      GuidedStep(
        'own-video',
        StepKind.observe,
        "A video taken by the phone's own camera app (4K, HEVC, HDR, slow "
            'motion if the phone has them): open it in the long-file check (Pick '
            "a file) and under A file of the Whole chain, which lists the app's "
            'own folder (Android: adb push <file> '
            '/sdcard/Android/data/dev.tom.media.tom_media_demo/files/; iOS: the '
            'Files app, On My iPhone > Tom Media Demo, or Finder); what opens, '
            'and whether the frames are upright.',
        target: 'Whole chain',
      ),
      GuidedStep(
        'hour',
        StepKind.check,
        'An hour: the long-file check over the test hour written on the '
            'device (sound only), then over an hour of video picked (made on '
            'mbp: ffmpeg -f lavfi -i testsrc2=size=1280x720:rate=30 -f lavfi '
            '-i sine=frequency=440 -t 3600 -c:v libx264 -c:a aac long.mp4, '
            'copied to the device); the time and the memory, and whether the '
            'app stays responsive.',
        target: 'hour',
      ),
      GuidedStep(
        'linux-without',
        StepKind.instruct,
        'Linux desktop: with gstreamer1.0-plugins-base and '
            'gstreamer1.0-plugins-good but without gstreamer1.0-libav and '
            'gstreamer1.0-plugins-bad (sudo apt remove them for this step if '
            'they are installed), run the extraction check and note which '
            'fixtures open.',
      ),
      GuidedStep(
        'linux-with',
        StepKind.instruct,
        'Linux desktop: sudo apt install gstreamer1.0-libav '
            'gstreamer1.0-plugins-bad and run the check again: MP4, MOV and MKV '
            'must open; open a video recorded there in the Whole chain.',
      ),
      GuidedStep(
        'windows-hevc',
        StepKind.instruct,
        'Windows without the HEVC Video Extensions (Apps > Installed apps): '
            'run the extraction check; does hevc_aac.mov open?',
      ),
      GuidedStep(
        'browsers',
        StepKind.instruct,
        'Safari and Firefox: start the demo with flutter run -d web-server '
            'in tom_media_demo, open the address in each with the developer '
            'console open and run the extraction check; which fixtures open, '
            'and are the frame times right?',
      ),
      _report,
    ],
  ),
  const GuidedRun(
    id: 'audiovideohand6',
    title: 'Transcripts on real phones, and of real speech on each desktop',
    where: 'iPhone or iPad, Android phone, mbp, legiondary01, a Linux desktop',
    steps: [
      GuidedStep(
        'transcript-check',
        StepKind.check,
        'Run the transcript check with whisper-base and parakeet-v3 (add '
            'whisper-small if the device has the memory); the models download '
            "from sherpa-onnx's GitHub release.",
        target: 'transcript',
      ),
      GuidedStep(
        'apple',
        StepKind.check,
        "iPhone or iPad: Apple's recognizer; allow Speech Recognition when "
            'asked (Siri and Dictation on in Settings).',
        target: 'apple',
      ),
      GuidedStep(
        'android-without',
        StepKind.check,
        "Android: the recognizer's check without the on-device speech packs.",
        target: 'android',
      ),
      GuidedStep(
        'android-with',
        StepKind.check,
        'Android: download the speech packs for English and German (Settings '
            '> System > Languages > Speech, or the Google app) and run it again.',
        target: 'android',
      ),
      GuidedStep(
        'real-speech',
        StepKind.observe,
        'Whole chain: Record sound, read a paragraph for a minute (English, '
            'then German), transcribe with every engine offered; note the text '
            'read and what each engine gave, with the times.',
        target: 'Whole chain',
      ),
      GuidedStep(
        'real-video',
        StepKind.observe,
        'Whole chain: Record video for 30 s and transcribe.',
        target: 'Whole chain',
      ),
      _report,
    ],
  ),
  const GuidedRun(
    id: 'audiovideohand7',
    title:
        'Analysis on real phones, of a real meeting, of speech recorded '
        'there, and real music',
    where: 'iPhone or iPad, Android phone, mbp, legiondary01, a Linux desktop',
    steps: [
      GuidedStep(
        'analysis-check',
        StepKind.check,
        'Run the analysis check: loudness, tempo and key (the generated '
            'music at its tempo and in its key, no key in speech), speech, '
            'speakers and sound events.',
        target: 'analysis',
      ),
      GuidedStep(
        'hour',
        StepKind.check,
        'An hour: the long-file check over the test hour, or a picked real '
            'hour of talk; then put the file into the Whole chain\'s folder '
            '(Android: adb push <file> '
            '/sdcard/Android/data/dev.tom.media.tom_media_demo/files/; iOS: the '
            'Files app or Finder), open it under A file and let it analyse; '
            'note the times and whether the app stays responsive.',
        target: 'hour',
      ),
      GuidedStep(
        'meeting',
        StepKind.observe,
        'A real meeting: ten minutes of three or four people talking (with '
            'their consent) in the Whole chain; how many speakers it found, '
            'and whether the turns match who spoke.',
        target: 'Whole chain',
      ),
      GuidedStep(
        'speech',
        StepKind.observe,
        'A minute of reading with pauses in the Whole chain: whether the '
            'speech stretches match the pauses, what the loudness and the sound '
            'events say, and that tempo and key say none (no beat, no key).',
        target: 'Whole chain',
      ),
      GuidedStep(
        'music',
        StepKind.instruct,
        'Real music for tempo and key: the pieces and their pieces.md in '
            '~/Music/tom_tempo_key/ on mbp (done for audiovideo14 on '
            '2026-12-09).',
      ),
      GuidedStep(
        'music-chain',
        StepKind.observe,
        'A piece of real music in the Whole chain (its file in the '
            'folder of A file, or recorded as it plays): the tempo and the key '
            'shown under the loudness, each with its second candidate and its '
            'confidence, against what the piece is.',
        target: 'Whole chain',
      ),
      _report,
    ],
  ),
];
