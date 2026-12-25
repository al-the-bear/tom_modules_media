/// The screen driven as a user would: the sample video taken, transcribed by
/// several engines side by side, analysed (tempo and key shown as none: it
/// is speech), its transcript shown with the export buttons.
///
/// The engines are Whisper base and Parakeet (fetched with their Download
/// buttons where they are not in the store), Whisper small to show a model
/// not yet downloaded, and Android's recognizer to
/// show an engine listed with its reason where it cannot run. Apple's is left
/// out: under `flutter test` on macOS the Speech Recognition permission is
/// asked of the process that started the test, which has no usage
/// description, and macOS ends the application; the check started with
/// `open` covers it.
///
/// Then the sample is opened again as a file (*A file*), from the
/// application's own folder and by a path typed in; the test uses `dart:io`
/// for that, so it runs on the native platforms only.
///
/// Last, sound and a video are recorded on the screen (*Record sound*,
/// *Record video*) with the recording and camera modules' panels, and each
/// recording is handed on to the extraction.
///
/// `flutter test integration_test/screen_test.dart -d <device>` with the
/// same `--dart-define`s as the check (`MIRROR`, `THREADS`).
library;

import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tom_media_demo_kit/chain.dart';
import 'package:tom_media_demo_kit/tom_media_demo_kit.dart';
import 'package:tom_media_example/chain_platform.dart';
import 'package:tom_media_example/platform.dart';
import 'package:tom_media_ui/tom_media_ui.dart';

/// Pumps until the extraction just started has ended, and checks that it
/// ended well and its facts are shown.
Future<void> pumpUntilExtracted(WidgetTester tester) async {
  await tester.pump();
  await pumpUntilIdle(tester);
  expect(
    find.textContaining('Extracting the sound and the frames\u2026 done in'),
    findsOneWidget,
  );
  expect(find.textContaining('320\u00d7240'), findsOneWidget);
}

/// Pumps until [finder] finds something, for at most [limit] of real time
/// (the engine works in an isolate or a Web Worker).
Future<void> pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  Duration limit = const Duration(minutes: 10),
}) async {
  // The log says where a run waits, should it hang.
  // ignore: avoid_print
  print('SCREEN_WAIT ${finder.describeMatch(Plurality.one)}');
  final Stopwatch clock = Stopwatch()..start();
  while (finder.evaluate().isEmpty) {
    if (clock.elapsed > limit) {
      fail('Not found within $limit: $finder');
    }
    await tester.pump(const Duration(milliseconds: 250));
  }
}

/// Pumps until no step is running (the status line's Cancel is gone).
Future<void> pumpUntilIdle(WidgetTester tester) async {
  final Stopwatch clock = Stopwatch()..start();
  while (find.text('Cancel').evaluate().isNotEmpty) {
    if (clock.elapsed > const Duration(minutes: 10)) fail('Still busy.');
    await tester.pump(const Duration(milliseconds: 250));
  }
}

/// Scrolls [finder] into the middle of the page and taps it.
Future<void> scrollAndTap(WidgetTester tester, Finder finder) async {
  // ignore: avoid_print
  print('SCREEN_TAP ${finder.describeMatch(Plurality.one)}');
  // The middle, not the edge `tester.ensureVisible` scrolls to: at the top
  // edge a tap can land beside the widget.
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await tester.pump(const Duration(milliseconds: 500));
  await tester.tap(finder);
  await tester.pump();
}

/// Records about three seconds with the panel on the screen and checks that
/// the recording, not the sample shown before it, was extracted: the panel
/// says what it saved, and with the extraction step in view the sample's
/// 320×240 facts give way to the recording's and the extraction is done.
Future<void> recordAndExtract(WidgetTester tester) async {
  final Finder record = find.widgetWithIcon(
    FilledButton,
    Icons.fiber_manual_record,
  );
  await pumpUntilFound(tester, record);
  await scrollAndTap(tester, record);
  final Finder stop = find.widgetWithIcon(FilledButton, Icons.stop);
  await pumpUntilFound(tester, stop);
  for (int i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
  await scrollAndTap(tester, stop);
  await pumpUntilFound(tester, find.textContaining('Saved '));
  // The extraction step below the panel, in view: a list builds only what
  // it shows, so a fact out of view would be absent whatever it says.
  await scrollDownTo(tester, find.text('2. Extraction'));
  final Stopwatch clock = Stopwatch()..start();
  while (find.textContaining('320\u00d7240').evaluate().isNotEmpty ||
      find.text('Cancel').evaluate().isNotEmpty) {
    if (clock.elapsed > const Duration(minutes: 2)) {
      fail('The recording was not extracted.');
    }
    await tester.pump(const Duration(milliseconds: 250));
  }
  expect(
    find.textContaining('Extracting the sound and the frames\u2026 done in'),
    findsOneWidget,
  );
}

/// Jumps the page back to its top (a drag would land on a view of its own
/// down there, the transcript or the waveform, and move that instead).
Future<void> scrollToTop(WidgetTester tester) async {
  final ScrollableState page = tester.state(
    find
        .descendant(
          of: find.byKey(const Key('chain-page')),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  page.position.jumpTo(0);
  await tester.pump(const Duration(milliseconds: 250));
}

/// Drags the page up until [finder] is built, then scrolls it into view.
Future<void> scrollDownTo(WidgetTester tester, Finder finder) async {
  for (int i = 0; i < 40 && finder.evaluate().isEmpty; i++) {
    await tester.drag(
      find.byKey(const Key('chain-page')),
      const Offset(0, -300),
    );
    await tester.pump(const Duration(milliseconds: 250));
  }
  await tester.ensureVisible(finder);
  await tester.pump(const Duration(milliseconds: 250));
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the chain on the screen, engines side by side', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ChainScreen(
          platform: ExampleChainPlatform.fromEnvironment(),
          engineFilter: (ChainEngine e) => e.id != 'apple',
        ),
      ),
    );

    final Finder sample = find.textContaining('Use speech_two.mp4');
    await pumpUntilFound(tester, sample);
    await scrollAndTap(tester, sample);
    await pumpUntilFound(tester, find.text('2. Extraction'));
    expect(find.textContaining('320×240'), findsOneWidget);
    expect(find.byType(Image), findsNWidgets(8));

    // Whisper small is not downloaded: listed with its size and a button.
    expect(find.textContaining('Not downloaded: 639 MB'), findsOneWidget);

    // Whisper base and Parakeet are fetched with their Download buttons
    // where they are not in the store yet (a fresh install).
    for (final String title in [
      'sherpa-onnx OpenAI Whisper base',
      'sherpa-onnx NVIDIA Parakeet TDT 0.6B v3',
    ]) {
      final Finder tile = find.ancestor(
        of: find.textContaining(title),
        matching: find.byType(ListTile),
      );
      if (tile.evaluate().isEmpty) continue;
      await scrollAndTap(
        tester,
        find.descendant(of: tile, matching: find.text('Download')),
      );
      final Stopwatch clock = Stopwatch()..start();
      while (tile.evaluate().isNotEmpty) {
        if (clock.elapsed > const Duration(minutes: 20)) {
          fail('$title not downloaded within 20 minutes');
        }
        await tester.pump(const Duration(milliseconds: 500));
      }
    }

    await pumpUntilIdle(tester);
    await scrollAndTap(tester, find.text('Transcribe with every engine'));
    // Android's recognizer comes last: its card says why it cannot run
    // (elsewhere: not Android; on Android: no on-device pack for the
    // language) or, where it can, holds its transcript.
    final Finder androidCard = find.byKey(const Key('result-android'));
    await pumpUntilFound(tester, androidCard);
    await pumpUntilIdle(tester);
    for (final String title in [
      'sherpa-onnx OpenAI Whisper base',
      'sherpa-onnx NVIDIA Parakeet TDT 0.6B v3',
    ]) {
      expect(find.textContaining(title), findsWidgets, reason: title);
    }
    final bool androidRan = find
        .descendant(
          of: androidCard,
          matching: find.textContaining('on the device'),
        )
        .evaluate()
        .isNotEmpty;
    expect(
      find.descendant(
        of: androidCard,
        matching: find.textContaining('Unavailable: '),
      ),
      androidRan ? findsNothing : findsOneWidget,
    );
    expect(
      find.textContaining('on the device'),
      findsNWidgets(androidRan ? 3 : 2),
    );

    await scrollDownTo(tester, find.text('Analyse'));
    await tester.tap(find.text('Analyse'));
    await tester.pump();
    await pumpUntilFound(tester, find.byType(MediaWaveformView));
    expect(find.textContaining('Loudness -2'), findsOneWidget);
    // The sample is speech: tempo and key say so.
    expect(find.text('Tempo: none (no beat)'), findsOneWidget);
    expect(find.text('Key: none (no key)'), findsOneWidget);
    expect(find.byType(MediaSpectrogramView), findsOneWidget);

    await scrollDownTo(tester, find.text('5. Transcript'));
    await scrollDownTo(tester, find.byType(MediaTranscriptView));
    expect(find.text('SRT'), findsOneWidget);
    expect(find.text('WebVTT'), findsOneWidget);

    // The same video opened as a file: once from the application's own
    // folder, where a file the phone's camera made is put, once by a path
    // typed in.
    final ByteData data = await DemoFixtures.load('chain/speech_two.mp4');
    final String folder = (await exampleInbox())!.folder;
    final File file = File('$folder/screen_test_speech_two.mp4');
    await file.writeAsBytes(data.buffer.asUint8List());
    try {
      await scrollToTop(tester);
      await scrollAndTap(tester, find.text('A file'));
      await pumpUntilFound(tester, find.text('screen_test_speech_two.mp4'));
      await scrollAndTap(tester, find.text('screen_test_speech_two.mp4'));
      await pumpUntilExtracted(tester);

      await scrollAndTap(tester, find.byKey(const Key('source-path')));
      await tester.enterText(find.byKey(const Key('source-path')), file.path);
      await scrollAndTap(tester, find.text('Open'));
      await pumpUntilExtracted(tester);
    } finally {
      await file.delete();
    }

    // Sound, then a video, recorded with the modules' panels and handed on.
    for (final String source in ['Record sound', 'Record video']) {
      // The sample again first, so each recording replaces its facts.
      await scrollToTop(tester);
      await scrollAndTap(tester, find.text('Sample video'));
      await scrollAndTap(tester, find.textContaining('Use speech_two.mp4'));
      await pumpUntilExtracted(tester);
      await scrollToTop(tester);
      await scrollAndTap(tester, find.text(source));
      await recordAndExtract(tester);
    }
  }, timeout: const Timeout(Duration(minutes: 60)));
}
