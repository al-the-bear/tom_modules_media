/// The widgets, pumped.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_media_ui/tom_media_ui.dart';

Widget host(Widget child) => MaterialApp(
  home: Scaffold(
    body: Center(child: SizedBox(width: 400, child: child)),
  ),
);

double fillOf(WidgetTester tester) => tester
    .widget<FractionallySizedBox>(
      find.byKey(const ValueKey('media-level-fill')),
    )
    .widthFactor!;

Color colorOf(WidgetTester tester) => tester
    .widget<ColoredBox>(
      find.descendant(
        of: find.byKey(const ValueKey('media-level-fill')),
        matching: find.byType(ColoredBox),
      ),
    )
    .color;

void main() {
  group('the level meter', () {
    testWidgets('fills to the level on its scale, coloured by '
        'loudness', (tester) async {
      await tester.pumpWidget(
        host(
          const MediaLevelMeter(
            level: AudioLevel(dbfs: -30, at: Duration.zero),
          ),
        ),
      );
      expect(fillOf(tester), 0.5);
      expect(colorOf(tester), Colors.green.shade600);
      expect(
        tester.getSemantics(find.byType(MediaLevelMeter)),
        matchesSemantics(label: 'Sound level', value: '-30 dB'),
      );

      await tester.pumpWidget(
        host(
          const MediaLevelMeter(level: AudioLevel(dbfs: -6, at: Duration.zero)),
        ),
      );
      expect(colorOf(tester), Colors.amber.shade700);

      await tester.pumpWidget(
        host(
          const MediaLevelMeter(level: AudioLevel(dbfs: -1, at: Duration.zero)),
        ),
      );
      final ThemeData theme = Theme.of(
        tester.element(find.byType(MediaLevelMeter)),
      );
      expect(colorOf(tester), theme.colorScheme.error);
    });

    testWidgets('is empty without a level and clamps at both ends', (
      tester,
    ) async {
      await tester.pumpWidget(host(const MediaLevelMeter(level: null)));
      expect(fillOf(tester), 0);
      await tester.pumpWidget(
        host(
          const MediaLevelMeter(
            level: AudioLevel(dbfs: AudioLevel.floorDbfs, at: Duration.zero),
          ),
        ),
      );
      expect(fillOf(tester), 0);
      await tester.pumpWidget(
        host(
          const MediaLevelMeter(
            level: AudioLevel(dbfs: -10, at: Duration.zero),
            range: 20,
          ),
        ),
      );
      expect(fillOf(tester), 0.5);
    });

    testWidgets('stands upright when asked', (tester) async {
      await tester.pumpWidget(
        host(
          const SizedBox(
            height: 100,
            child: Align(
              child: MediaLevelMeter(
                level: AudioLevel(dbfs: -45, at: Duration.zero),
                axis: Axis.vertical,
              ),
            ),
          ),
        ),
      );
      final box = tester.widget<FractionallySizedBox>(
        find.byKey(const ValueKey('media-level-fill')),
      );
      expect([box.widthFactor, box.heightFactor], [1, 0.25]);
      expect(tester.getSize(find.byType(MediaLevelMeter)).width, 12);
    });
  });

  group('the record button', () {
    testWidgets('records, stops, pauses and resumes through its states', (
      tester,
    ) async {
      final List<String> calls = [];
      Widget button(MediaRecordButtonState state) => host(
        MediaRecordButton(
          state: state,
          elapsed: const Duration(minutes: 1, seconds: 5),
          onRecord: () => calls.add('record'),
          onStop: () => calls.add('stop'),
          onPause: () => calls.add('pause'),
          onResume: () => calls.add('resume'),
        ),
      );

      await tester.pumpWidget(button(MediaRecordButtonState.idle));
      expect(find.text('1:05'), findsNothing);
      await tester.tap(find.text('Record'));

      await tester.pumpWidget(button(MediaRecordButtonState.starting));
      expect(find.text('Starting…'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      await tester.pumpWidget(button(MediaRecordButtonState.recording));
      expect(find.text('1:05'), findsOneWidget);
      await tester.tap(find.text('Pause'));

      await tester.pumpWidget(button(MediaRecordButtonState.paused));
      await tester.tap(find.text('Resume'));
      await tester.tap(find.text('Stop'));

      await tester.pumpWidget(button(MediaRecordButtonState.stopping));
      expect(find.text('Saving…'), findsOneWidget);
      expect(calls, ['record', 'pause', 'resume', 'stop']);
    });

    testWidgets('has no pause where the recorder cannot pause', (tester) async {
      await tester.pumpWidget(
        host(
          MediaRecordButton(
            state: MediaRecordButtonState.recording,
            onStop: () {},
          ),
        ),
      );
      expect(find.text('Pause'), findsNothing);
      expect(find.text('Stop'), findsOneWidget);
    });

    testWidgets('says why nothing can be recorded', (tester) async {
      await tester.pumpWidget(
        host(
          const MediaRecordButton(
            state: MediaRecordButtonState.unavailable,
            unavailableReason: 'There is no microphone.',
          ),
        ),
      );
      expect(find.text('There is no microphone.'), findsOneWidget);
      final button = tester.widget<FilledButton>(find.byType(FilledButton));
      expect(button.onPressed, isNull);
    });

    testWidgets('takes its words from the application', (tester) async {
      await tester.pumpWidget(
        host(
          MediaRecordButton(
            state: MediaRecordButtonState.idle,
            onRecord: () {},
            labels: const MediaRecordButtonLabels(record: 'Aufnehmen'),
          ),
        ),
      );
      expect(find.text('Aufnehmen'), findsOneWidget);
    });

    test('the time is written m:ss, and h:mm:ss from an hour', () {
      expect(MediaRecordButton.formatElapsed(Duration.zero), '0:00');
      expect(
        MediaRecordButton.formatElapsed(const Duration(seconds: 599)),
        '9:59',
      );
      expect(
        MediaRecordButton.formatElapsed(
          const Duration(hours: 1, minutes: 2, seconds: 3),
        ),
        '1:02:03',
      );
    });
  });

  group('the device picker', () {
    const MediaDevice builtIn = MediaDevice(
      id: 'a',
      label: 'Built-in microphone',
      kind: MediaDeviceKind.microphone,
    );
    const MediaDevice headset = MediaDevice(
      id: 'b',
      label: 'Headset',
      kind: MediaDeviceKind.microphone,
    );

    testWidgets('offers the default first and the devices after it', (
      tester,
    ) async {
      MediaDevice? chosen = builtIn;
      await tester.pumpWidget(
        host(
          MediaDevicePicker(
            devices: const [builtIn, headset],
            selected: null,
            label: 'Microphone',
            onChanged: (d) => chosen = d,
          ),
        ),
      );
      expect(find.text('Microphone'), findsOneWidget);
      expect(find.text('System default'), findsOneWidget);
      await tester.tap(find.text('System default'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Headset').last);
      await tester.pumpAndSettle();
      expect(chosen, headset);
    });

    testWidgets('shows a device that went away as the default', (tester) async {
      await tester.pumpWidget(
        host(
          MediaDevicePicker(
            devices: const [builtIn],
            selected: headset,
            onChanged: (_) {},
          ),
        ),
      );
      expect(find.text('System default'), findsOneWidget);
    });

    testWidgets('is off while recording, and says when there is no '
        'device', (tester) async {
      await tester.pumpWidget(
        host(
          MediaDevicePicker(
            devices: const [builtIn],
            selected: builtIn,
            enabled: false,
            onChanged: (_) {},
          ),
        ),
      );
      final field = tester.widget<DropdownButton<MediaDevice?>>(
        find.byType(DropdownButton<MediaDevice?>),
      );
      expect(field.onChanged, isNull);
      await tester.pumpWidget(
        host(
          MediaDevicePicker(
            devices: const [],
            selected: null,
            onChanged: (_) {},
          ),
        ),
      );
      expect(find.text('No device found'), findsOneWidget);
    });
  });
}
