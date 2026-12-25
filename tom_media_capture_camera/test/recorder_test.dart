/// The camera recorder against a stand-in for the camera plugins.
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_media_capture_camera/testing.dart';

final Uint8List mp4 = File(
  'test/fixtures/picture_320x240.mp4',
).readAsBytesSync();

typedef Rig = ({
  CameraVideoRecorder recorder,
  FakeCameraBackend backend,
  List<String> discarded,
});

Rig rig({
  VideoRecorderPlatform platform = VideoRecorderPlatform.macos,
  bool readBack = true,
  List<CameraDescription>? cameras,
  Duration openTimeout = const Duration(seconds: 60),
}) {
  final FakeCameraBackend backend = FakeCameraBackend(cameras: cameras);
  final List<String> discarded = [];
  return (
    recorder: CameraVideoRecorder(
      backend: backend,
      platform: platform,
      openTimeout: openTimeout,
      readBack: readBack
          ? (String location) async => MemoryMediaByteReader(mp4)
          : null,
      discard: (String location) async => discarded.add(location),
    ),
    backend: backend,
    discarded: discarded,
  );
}

const CameraDescription back = CameraDescription(
  name: '0',
  lensDirection: CameraLensDirection.back,
  sensorOrientation: 90,
);
const CameraDescription front = CameraDescription(
  name: '1',
  lensDirection: CameraLensDirection.front,
  sensorOrientation: 270,
);

void main() {
  test('sizes in pixels map to the nearest preset', () {
    expect(presetFor(320, 240), ResolutionPreset.low);
    expect(presetFor(640, 480), ResolutionPreset.medium);
    expect(presetFor(1280, 720), ResolutionPreset.high);
    expect(presetFor(720, 1280), ResolutionPreset.high);
    expect(presetFor(1920, 1080), ResolutionPreset.veryHigh);
    expect(presetFor(3840, 2160), ResolutionPreset.ultraHigh);
    expect(presetFor(8000, 6000), ResolutionPreset.max);
  });

  group('capabilities', () {
    test('MP4 on the desktops, without pause', () async {
      final r = rig();
      final can = await r.recorder.capabilities();
      expect(can.available, isTrue);
      expect(can.mimeType, 'video/mp4');
      expect(can.pause, isFalse);
    });

    test('WebM in the browser, with pause', () async {
      final r = rig(platform: VideoRecorderPlatform.web);
      final can = await r.recorder.capabilities();
      expect([can.mimeType, can.pause], ['video/webm', true]);
    });

    test('Linux names GStreamer', () async {
      final r = rig(platform: VideoRecorderPlatform.linux);
      expect(
        (await r.recorder.capabilities()).requirements.single,
        contains('GStreamer'),
      );
    });

    test('no camera is unavailable with its code, not an error at run '
        'time', () async {
      final r = rig(cameras: []);
      final can = await r.recorder.capabilities();
      expect(can.available, isFalse);
      expect(can.code, MediaErrorCode.noDevice);
      await expectLater(
        r.recorder.start(const VideoRecordingSettings()),
        throwsA(isA<MediaNoDevice>()),
      );
    });

    test('a platform that cannot list cameras says why', () async {
      final r = rig(platform: VideoRecorderPlatform.linux);
      r.backend.listError = CameraException(
        'cameraNotReadable',
        'GStreamer element v4l2src not found',
      );
      final can = await r.recorder.capabilities();
      expect(can.available, isFalse);
      expect(can.code, MediaErrorCode.unavailable);
      expect(can.reason, contains('v4l2src'));
    });
  });

  group('devices and permission', () {
    test('cameras are listed with names to show', () async {
      const CameraDescription mac = CameraDescription(
        name: 'FaceTime HD Camera (47B4B64B-7067-4B9C-AD2B-AE273A71F4B5)',
        lensDirection: CameraLensDirection.external,
        sensorOrientation: 0,
      );
      const CameraDescription windows = CameraDescription(
        name:
            r'Integrated Camera (\\?\usb#vid_04f2&pid_b7b6&mi_00#8&16f8534'
            r'&3&0000#{e5323777-f976-4f5b-9b55-b94699c46e44}\global)',
        lensDirection: CameraLensDirection.external,
        sensorOrientation: 0,
      );
      const CameraDescription named = CameraDescription(
        name: 'Studio Camera (USB 3.0)',
        lensDirection: CameraLensDirection.external,
        sensorOrientation: 0,
      );
      final r = rig(
        cameras: [
          back,
          front,
          FakeCameraBackend.defaultCamera,
          mac,
          windows,
          named,
        ],
      );
      final devices = await r.recorder.devices();
      expect(devices.map((d) => d.label), [
        'Back camera',
        'Front camera',
        'FaceTime HD Camera',
        'FaceTime HD Camera',
        'Integrated Camera',
        'Studio Camera (USB 3.0)',
      ]);
      expect(devices[3].id, mac.name);
    });

    test('Windows and Linux are not asked', () async {
      for (final platform in [
        VideoRecorderPlatform.windows,
        VideoRecorderPlatform.linux,
      ]) {
        expect(
          await rig(platform: platform).recorder.permission(request: true),
          MediaPermissionState.notApplicable,
        );
      }
    });

    test('asking opens a camera, which shows the dialog', () async {
      final r = rig(platform: VideoRecorderPlatform.ios, cameras: [back]);
      expect(await r.recorder.permission(), MediaPermissionState.notDetermined);
      expect(r.backend.drivers, isEmpty);
      expect(
        await r.recorder.permission(request: true),
        MediaPermissionState.granted,
      );
      await Future<void>.delayed(Duration.zero);
      expect(r.backend.drivers.single.preset, ResolutionPreset.low);
      expect(r.backend.drivers.single.calls, ['initialize', 'dispose']);
      expect(await r.recorder.permission(), MediaPermissionState.granted);
    });

    test('a refusal, for now or for good', () async {
      final r = rig(platform: VideoRecorderPlatform.ios);
      r.backend.openError = CameraException('CameraAccessDenied', 'No.');
      expect(
        await r.recorder.permission(request: true),
        MediaPermissionState.denied,
      );
      r.backend.openError = CameraException(
        'CameraAccessDeniedWithoutPrompt',
        'Settings.',
      );
      expect(
        await r.recorder.permission(request: true),
        MediaPermissionState.permanentlyDenied,
      );
      expect(
        await r.recorder.permission(request: true),
        MediaPermissionState.permanentlyDenied,
      );
    });

    test('an unanswered dialog ends after its own time limit', () async {
      final r = rig(platform: VideoRecorderPlatform.android);
      final Completer<void> gate = Completer<void>();
      r.backend.openGate = gate;
      expect(
        await r.recorder.permission(
          request: true,
          timeout: const Duration(milliseconds: 30),
        ),
        MediaPermissionState.notDetermined,
      );
      gate.complete();
      await Future<void>.delayed(Duration.zero);
      expect(r.backend.drivers.single.calls.last, 'dispose');
    });
  });

  group('recording', () {
    test('records from the size asked and reads the recording back', () async {
      final r = rig();
      final List<MediaProgress> progress = [];
      final session = await r.recorder.start(
        const VideoRecordingSettings(width: 1920, height: 1080, frameRate: 30),
        onProgress: progress.add,
      );
      final FakeCameraDriver driver = r.backend.drivers.single;
      expect(driver.preset, ResolutionPreset.veryHigh);
      expect([driver.enableAudio, driver.fps], [true, 30]);
      expect(progress.map((p) => p.note), [
        'Starting the camera',
        'The camera is running',
      ]);
      expect(session.levels, emitsDone);
      final MediaRecording recording = await session.stop();
      expect(recording.source, MediaSource.file('memory/video.mp4'));
      expect(recording.mimeType, 'video/mp4');
      // The header's size, not the one asked for.
      expect([recording.width, recording.height], [320, 240]);
      expect([recording.sampleRate, recording.channels], [44100, 1]);
      expect(recording.duration.inMilliseconds, closeTo(1000, 30));
      expect(recording.sizeBytes, mp4.length);
      expect(driver.calls, ['initialize', 'start', 'stop', 'dispose']);
      expect(
        await session.ended,
        const RecordingEnd(RecordingEndReason.stopped),
      );
    });

    test('in the browser the recording is a WebM blob', () async {
      final r = rig(platform: VideoRecorderPlatform.web, readBack: false);
      r.backend.recordingLocation = 'blob:http://localhost/1234';
      final session = await r.recorder.start(
        const VideoRecordingSettings(withAudio: false),
      );
      final MediaRecording recording = await session.stop();
      expect(
        recording.source,
        MediaSource.url(
          Uri.parse('blob:http://localhost/1234'),
          mimeType: 'video/webm',
        ),
      );
      expect([recording.width, recording.height], [1280, 720]);
      expect(recording.channels, isNull);
    });

    test('pause is refused on the desktops and works on a phone', () async {
      final desktop = rig();
      final s1 = await desktop.recorder.start(const VideoRecordingSettings());
      await expectLater(s1.pause(), throwsA(isA<MediaUnavailable>()));
      await s1.cancel();
      final phone = rig(platform: VideoRecorderPlatform.android);
      final s2 = await phone.recorder.start(const VideoRecordingSettings());
      await s2.pause();
      expect(s2.state, RecordingState.paused);
      await s2.resume();
      expect(s2.state, RecordingState.recording);
      expect(phone.backend.drivers.single.calls, [
        'initialize',
        'start',
        'pause',
        'resume',
      ]);
      await s2.cancel();
    });

    test('a camera opened first shows its preview, records twice and '
        'closes', () async {
      final r = rig();
      final OpenedCamera camera = await r.recorder.open(
        const VideoRecordingSettings(),
      );
      expect(camera.pictureSize, const Size(1280, 720));
      expect(camera.device.label, 'FaceTime HD Camera');
      final first = await camera.record();
      await expectLater(camera.record(), throwsA(isA<MediaFailed>()));
      await first.stop();
      expect(camera.isOpen, isTrue, reason: 'the camera stays open');
      final second = await camera.record();
      await camera.close();
      expect((await second.ended).reason, RecordingEndReason.cancelled);
      expect(r.discarded, ['memory/video.mp4']);
      expect(camera.isOpen, isFalse);
      await expectLater(camera.record(), throwsA(isA<MediaFailed>()));
    });

    test('a camera that fails while recording ends the session and keeps '
        'the file', () async {
      final r = rig();
      final session = await r.recorder.start(const VideoRecordingSettings());
      r.backend.drivers.single.fail('The camera was disconnected.');
      final RecordingEnd end = await session.ended;
      expect(end.reason, RecordingEndReason.deviceLost);
      expect((await session.stop()).mimeType, 'video/mp4');
      expect(session.state, RecordingState.stopped);
    });

    test('a choice that cannot be honoured is refused', () async {
      final r = rig(cameras: [back]);
      await expectLater(
        r.recorder.start(
          const VideoRecordingSettings(
            microphone: MediaDevice(
              id: 'm',
              label: 'Headset',
              kind: MediaDeviceKind.microphone,
            ),
          ),
        ),
        throwsA(isA<MediaUnsupported>()),
      );
      await expectLater(
        r.recorder.start(
          const VideoRecordingSettings(
            camera: MediaDevice(
              id: '7',
              label: 'USB camera',
              kind: MediaDeviceKind.camera,
            ),
          ),
        ),
        throwsA(
          isA<MediaNoDevice>().having(
            (e) => e.message,
            'message',
            contains('USB camera'),
          ),
        ),
      );
      final devices = await r.recorder.devices();
      final session = await r.recorder.start(
        VideoRecordingSettings(camera: devices.single),
      );
      expect(r.backend.drivers.single.camera, back);
      await session.cancel();
    });

    test('a camera that does not start in time is a typed error', () async {
      final r = rig(openTimeout: const Duration(milliseconds: 30));
      r.backend.openGate = Completer<void>();
      await expectLater(
        r.recorder.start(const VideoRecordingSettings()),
        throwsA(
          isA<MediaFailed>().having(
            (e) => e.message,
            'message',
            contains('did not start'),
          ),
        ),
      );
    });

    test('a refused permission at the start is a typed error', () async {
      final r = rig(platform: VideoRecorderPlatform.ios);
      r.backend.openError = CameraException('AudioAccessDenied', 'No mic.');
      await expectLater(
        r.recorder.start(const VideoRecordingSettings()),
        throwsA(isA<MediaPermissionRefused>()),
      );
      expect(await r.recorder.permission(), MediaPermissionState.denied);
    });

    test('a cancelled token stops the start', () async {
      final r = rig();
      final TomCancellationSource source = TomCancellationSource();
      r.backend.openGate = Completer<void>();
      final Future<Object?> starting = r.recorder.start(
        const VideoRecordingSettings(),
        cancel: source.token,
      );
      source.cancel('user');
      await expectLater(starting, throwsA(isA<TomOperationCancelled>()));
    });

    test('dispose closes every open camera', () async {
      final r = rig();
      final OpenedCamera camera = await r.recorder.open(
        const VideoRecordingSettings(),
      );
      await r.recorder.dispose();
      expect(camera.isOpen, isFalse);
      await expectLater(r.recorder.capabilities(), throwsA(isA<MediaFailed>()));
    });
  });

  group('the preview', () {
    testWidgets('waits for the camera, then shows it', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: MediaCameraPreview(camera: null)),
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Starting the camera…'), findsOneWidget);

      final r = rig();
      final OpenedCamera camera = await r.recorder.open(
        const VideoRecordingSettings(),
      );
      await tester.pumpWidget(
        MaterialApp(home: MediaCameraPreview(camera: camera)),
      );
      expect(find.byKey(const ValueKey('fake-camera-preview')), findsOneWidget);
      await camera.close();
      await tester.pumpWidget(
        MaterialApp(
          home: MediaCameraPreview(
            camera: camera,
            waiting: const Text('closed'),
          ),
        ),
      );
      expect(find.text('closed'), findsOneWidget);
    });
  });
}
