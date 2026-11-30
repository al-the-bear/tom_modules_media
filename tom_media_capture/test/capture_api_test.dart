/// The recording API through its fakes: capabilities, permission, devices,
/// sessions, and every way a start is refused.
library;

import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:tom_media_capture/testing.dart';

void main() {
  group('permission states', () {
    test('granted and not-applicable allow recording, the others do not', () {
      expect(
        {for (final s in MediaPermissionState.values) s: s.allowsRecording},
        {
          MediaPermissionState.granted: true,
          MediaPermissionState.notDetermined: false,
          MediaPermissionState.denied: false,
          MediaPermissionState.permanentlyDenied: false,
          MediaPermissionState.notApplicable: true,
        },
      );
    });
  });

  group('capabilities', () {
    test('an available audio recorder says what it records', () {
      const can = AudioRecorderCapabilities.available(
        formats: [AudioFileFormat.wav],
        pause: false,
        requirements: ['ffmpeg, for AAC, Opus and FLAC'],
      );
      expect(can.available, isTrue);
      expect(can.reason, isNull);
      expect(can.toJson(), {
        'available': true,
        'formats': ['wav'],
        'pause': false,
        'sampleStream': true,
        'requirements': ['ffmpeg, for AAC, Opus and FLAC'],
      });
    });

    test('an unavailable recorder offers nothing and says why', () {
      const audio = AudioRecorderCapabilities.unavailable(
        'No microphone.',
        code: MediaErrorCode.noDevice,
      );
      expect(audio.available, isFalse);
      expect(audio.formats, isEmpty);
      expect(audio.pause, isFalse);
      expect(audio.sampleStream, isFalse);
      expect(audio.ensure, throwsA(isA<MediaNoDevice>()));
      const video = VideoRecorderCapabilities.unavailable('No camera plugin.');
      expect(video.mimeType, isNull);
      expect(video.code, MediaErrorCode.unavailable);
      expect(video.toJson(), {
        'available': false,
        'code': 'unavailable',
        'reason': 'No camera plugin.',
        'pause': false,
      });
    });

    test('a video recorder says the type it records', () {
      const can = VideoRecorderCapabilities.available(mimeType: 'video/webm');
      expect(can.toJson(), {
        'available': true,
        'mimeType': 'video/webm',
        'pause': true,
      });
    });
  });

  group('the fake audio recorder', () {
    test('records in a session that reports levels and samples', () async {
      final MediaAudioRecorder recorder = FakeAudioRecorder();
      final can = await recorder.capabilities();
      expect(can.available, isTrue);
      expect(can.formats, [AudioFileFormat.aacLc, AudioFileFormat.wav]);
      expect(await recorder.permission(), MediaPermissionState.granted);
      expect(await recorder.devices(), [FakeAudioRecorder.defaultMicrophone]);

      final session = await recorder.start(const AudioRecordingSettings());
      final fake = session as FakeRecordingSession;
      expect(session.state, RecordingState.recording);
      final levels = <AudioLevel>[];
      final samples = <AudioChunk>[];
      session.levels.listen(levels.add);
      session.samples.listen(samples.add);
      fake.emitLevel(-30, const Duration(milliseconds: 100));
      fake.emitSamples(
        AudioChunk(format: PcmFormat.speech, samples: Float32List(160)),
      );
      await Future<void>.delayed(Duration.zero);
      expect(levels.single.dbfs, -30);
      expect(samples.single.frames, 160);
      expect(session.elapsed, const Duration(milliseconds: 100));

      await session.pause();
      expect(session.state, RecordingState.paused);
      await session.resume();
      final recording = await session.stop();
      expect(session.state, RecordingState.stopped);
      expect(recording.mimeType, 'audio/mp4');
      expect(recording.source.label, 'recording.m4a');
      expect(recording.isVideo, isFalse);
      expect(fake.calls, ['pause', 'resume', 'stop']);
      expect(session.stop, throwsA(isA<MediaFailed>()));
    });

    test('asking turns an undetermined permission into the scripted '
        'answer', () async {
      final recorder = FakeAudioRecorder(
        permissionState: MediaPermissionState.notDetermined,
      )..permissionAfterRequest = MediaPermissionState.denied;
      expect(await recorder.permission(), MediaPermissionState.notDetermined);
      expect(
        await recorder.permission(request: true),
        MediaPermissionState.denied,
      );
      expect(
        recorder.start(const AudioRecordingSettings()),
        throwsA(isA<MediaPermissionRefused>()),
      );
    });

    test('a start is refused with the typed error of its reason', () async {
      final unavailable = FakeAudioRecorder(
        capability: const AudioRecorderCapabilities.unavailable(
          'Recording needs parecord.',
        ),
      );
      await expectLater(
        unavailable.start(const AudioRecordingSettings()),
        throwsA(
          isA<MediaUnavailable>().having(
            (e) => e.message,
            'message',
            'Recording needs parecord.',
          ),
        ),
      );
      final noDevice = FakeAudioRecorder(devices: []);
      await expectLater(
        noDevice.start(const AudioRecordingSettings()),
        throwsA(isA<MediaNoDevice>()),
      );
      final recorder = FakeAudioRecorder();
      await expectLater(
        recorder.start(
          const AudioRecordingSettings(
            device: MediaDevice(
              id: 'gone',
              label: 'USB microphone',
              kind: MediaDeviceKind.microphone,
            ),
          ),
        ),
        throwsA(
          isA<MediaNoDevice>().having(
            (e) => e.message,
            'message',
            contains('USB microphone'),
          ),
        ),
      );
      await expectLater(
        recorder.start(
          const AudioRecordingSettings(format: AudioFileFormat.opus),
        ),
        throwsA(isA<MediaUnsupported>()),
      );
      expect(recorder.started, isEmpty);
    });

    test('a cancelled token stops every call', () async {
      final recorder = FakeAudioRecorder();
      final source = TomCancellationSource()..cancel('user');
      for (final call in <Future<Object?> Function()>[
        () => recorder.capabilities(cancel: source.token),
        () => recorder.permission(cancel: source.token),
        () => recorder.devices(cancel: source.token),
        () => recorder.start(
          const AudioRecordingSettings(),
          cancel: source.token,
        ),
      ]) {
        await expectLater(call(), throwsA(isA<TomOperationCancelled>()));
      }
    });

    test('a recorder that cannot pause says so', () async {
      final recorder = FakeAudioRecorder(
        capability: const AudioRecorderCapabilities.available(
          formats: [AudioFileFormat.wav],
          pause: false,
        ),
      );
      final session = await recorder.start(
        const AudioRecordingSettings(format: AudioFileFormat.wav),
      );
      expect(session.pause, throwsA(isA<MediaUnavailable>()));
    });

    test('a session says how it ended', () async {
      final recorder = FakeAudioRecorder();
      final stopped = await recorder.start(const AudioRecordingSettings());
      await stopped.stop();
      expect(
        await stopped.ended,
        const RecordingEnd(RecordingEndReason.stopped),
      );
      expect((await stopped.ended).bySystem, isFalse);

      final cancelled = await recorder.start(const AudioRecordingSettings());
      await cancelled.cancel();
      expect((await cancelled.ended).reason, RecordingEndReason.cancelled);
    });

    test('a session the system ended still gives what was recorded', () async {
      final recorder = FakeAudioRecorder();
      final session = await recorder.start(const AudioRecordingSettings());
      await (session as FakeRecordingSession).endBySystem(
        RecordingEndReason.interrupted,
        'A call came in.',
      );
      final end = await session.ended;
      expect(end.bySystem, isTrue);
      expect(end.toString(), 'interrupted: A call came in.');
      expect(session.state, RecordingState.stopped);
      expect((await session.stop()).mimeType, 'audio/mp4');
      expect(session.pause, throwsA(isA<MediaFailed>()));
    });

    test('dispose cancels an open session, whose streams end', () async {
      final recorder = FakeAudioRecorder();
      final session = await recorder.start(const AudioRecordingSettings());
      final done = session.levels.drain<void>();
      await recorder.dispose();
      await done;
      expect(session.state, RecordingState.stopped);
      expect(recorder.disposed, isTrue);
      expect(recorder.sessions.single.calls, ['cancel']);
      await session.cancel();
      expect(recorder.sessions.single.calls, ['cancel']);
    });
  });

  group('the fake video recorder', () {
    test('records a picture of the size asked for, with progress on '
        'start', () async {
      final MediaVideoRecorder recorder = FakeVideoRecorder();
      expect((await recorder.capabilities()).mimeType, 'video/mp4');
      expect(await recorder.devices(), [FakeVideoRecorder.defaultCamera]);
      final notes = <String?>[];
      final session = await recorder.start(
        const VideoRecordingSettings(width: 640, height: 480),
        onProgress: (p) => notes.add(p.note),
      );
      expect(notes, ['opening the camera']);
      final recording = await session.stop();
      expect(recording.isVideo, isTrue);
      expect((recording.width, recording.height), (640, 480));
      expect(recording.mimeType, 'video/mp4');
      expect(recording.source.label, 'recording.mp4');
    });

    test('a browser records WebM, and without sound has no channels', () async {
      final recorder = FakeVideoRecorder(
        capability: const VideoRecorderCapabilities.available(
          mimeType: 'video/webm',
        ),
      );
      final session = await recorder.start(
        const VideoRecordingSettings(withAudio: false),
      );
      final recording = await session.stop();
      expect(recording.mimeType, 'video/webm');
      expect(recording.channels, isNull);
      expect(recorder.started.single.withAudio, isFalse);
    });

    test('no camera is a typed error', () async {
      final recorder = FakeVideoRecorder(devices: []);
      await expectLater(
        recorder.start(const VideoRecordingSettings()),
        throwsA(isA<MediaNoDevice>()),
      );
    });
  });
}
