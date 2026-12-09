/// The recorder against a stand-in for `record`.
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:record/record.dart';
import 'package:tom_media_capture_record/testing.dart';

final Uint8List m4a = File('test/fixtures/tone_aac_mono.m4a').readAsBytesSync();

/// [frames] frames of a 16-bit tone at half scale in [channels] channels.
Uint8List tone(int frames, {int channels = 1}) {
  final ByteData data = ByteData(frames * channels * 2);
  for (int i = 0; i < frames * channels; i++) {
    data.setInt16(i * 2, i.isEven ? 16384 : -16384, Endian.little);
  }
  return data.buffer.asUint8List();
}

typedef Rig = ({
  RecordAudioRecorder recorder,
  FakeRecordBackend backend,
  MemoryRecordHost host,
});

Rig rig({
  RecorderPlatform platform = RecorderPlatform.macos,
  bool granted = true,
  List<String> missing = const [],
  bool browser = false,
  Set<AudioEncoder>? failing,
  Set<AudioEncoder>? claimed,
  List<InputDevice>? devices,
}) {
  final MemoryRecordHost host = MemoryRecordHost(
    missing: missing,
    browser: browser,
  );
  final FakeRecordBackend backend = FakeRecordBackend(
    host: host,
    granted: granted,
    failing: failing,
    claimed: claimed,
    devices: devices,
    fileContent: {AudioEncoder.aacLc: m4a},
  );
  return (
    recorder: RecordAudioRecorder(
      host: host,
      backend: backend,
      platform: platform,
    ),
    backend: backend,
    host: host,
  );
}

void main() {
  group('permission', () {
    test('a desktop program on Windows or Linux is not asked', () async {
      for (final RecorderPlatform platform in [
        RecorderPlatform.windows,
        RecorderPlatform.linux,
      ]) {
        final r = rig(platform: platform, granted: false);
        expect(
          await r.recorder.permission(request: true),
          MediaPermissionState.notApplicable,
        );
      }
    });

    test('not asked yet, then granted on asking', () async {
      final r = rig(granted: false);
      expect(await r.recorder.permission(), MediaPermissionState.notDetermined);
      expect(
        await r.recorder.permission(request: true),
        MediaPermissionState.granted,
      );
      expect(await r.recorder.permission(), MediaPermissionState.granted);
    });

    test('refused on asking, and refused afterwards', () async {
      final r = rig(granted: false);
      r.backend.grantOnRequest = false;
      expect(
        await r.recorder.permission(request: true),
        MediaPermissionState.denied,
      );
      expect(await r.recorder.permission(), MediaPermissionState.denied);
      await expectLater(
        r.recorder.start(const AudioRecordingSettings()),
        throwsA(isA<MediaPermissionRefused>()),
      );
    });

    test('an unanswered dialog ends after its own time limit', () async {
      final r = rig(granted: false);
      r.backend.grantOnRequest = null;
      final Stopwatch clock = Stopwatch()..start();
      expect(
        await r.recorder.permission(
          request: true,
          timeout: const Duration(milliseconds: 50),
        ),
        MediaPermissionState.notDetermined,
      );
      expect(clock.elapsed, lessThan(const Duration(seconds: 5)));
    });

    test('a cancelled token ends the wait for the dialog', () async {
      final r = rig(granted: false);
      r.backend.grantOnRequest = null;
      final TomCancellationSource source = TomCancellationSource();
      final Future<MediaPermissionState> asking = r.recorder.permission(
        request: true,
      );
      final Future<MediaPermissionState> cancelled = r.recorder.permission(
        request: true,
        cancel: source.token,
      );
      source.cancel('closed');
      await expectLater(cancelled, throwsA(isA<TomOperationCancelled>()));
      expect(asking, isA<Future<MediaPermissionState>>());
    });
  });

  group('capabilities', () {
    test('formats are tested by starting, and one that fails is not '
        'offered', () async {
      final r = rig(failing: {AudioEncoder.flac});
      final can = await r.recorder.capabilities();
      expect(can.available, isTrue);
      expect(can.formats, [AudioFileFormat.aacLc, AudioFileFormat.wav]);
      expect(can.sampleStream, isTrue);
      expect(can.pause, isTrue);
      expect(r.backend.calls, [
        'start aacLc',
        'cancel',
        'start flac',
        'cancel',
        'startStream',
        'cancel',
      ]);
      expect(r.host.files, isEmpty);
      // Asked again, the answer is kept: nothing starts.
      r.backend.calls.clear();
      expect((await r.recorder.capabilities()).formats, can.formats);
      expect(r.backend.calls, isEmpty);
    });

    test('Opus is not even tried on Apple, and tried on Android', () async {
      final apple = rig(platform: RecorderPlatform.ios);
      await apple.recorder.capabilities();
      expect(apple.backend.calls, isNot(contains('start opus')));
      final android = rig(platform: RecorderPlatform.android);
      expect((await android.recorder.capabilities()).formats, [
        AudioFileFormat.aacLc,
        AudioFileFormat.opus,
        AudioFileFormat.flac,
        AudioFileFormat.wav,
      ]);
    });

    test('the browser offers Opus and WAV', () async {
      final r = rig(platform: RecorderPlatform.web, browser: true);
      expect((await r.recorder.capabilities()).formats, [
        AudioFileFormat.opus,
        AudioFileFormat.wav,
      ]);
    });

    test('without the permission the claimed formats are offered, and '
        'tested once it is given', () async {
      final r = rig(granted: false, failing: {AudioEncoder.flac});
      final can = await r.recorder.capabilities();
      expect(can.formats, [
        AudioFileFormat.aacLc,
        AudioFileFormat.flac,
        AudioFileFormat.wav,
      ]);
      expect(r.backend.calls, isEmpty);
      r.backend.granted = true;
      await expectLater(
        r.recorder.start(
          const AudioRecordingSettings(format: AudioFileFormat.flac),
        ),
        throwsA(isA<MediaUnsupported>()),
      );
      expect((await r.recorder.capabilities()).formats, [
        AudioFileFormat.aacLc,
        AudioFileFormat.wav,
      ]);
    });

    test(
      'Linux without parecord is unavailable, with what to install',
      () async {
        final r = rig(
          platform: RecorderPlatform.linux,
          missing: ['parecord', 'pactl', 'ffmpeg'],
        );
        final can = await r.recorder.capabilities();
        expect(can.available, isFalse);
        expect(can.reason, contains('parecord'));
        expect(can.requirements, hasLength(2));
        await expectLater(
          r.recorder.start(const AudioRecordingSettings()),
          throwsA(isA<MediaUnavailable>()),
        );
      },
    );

    test('Linux without ffmpeg records WAV and names ffmpeg', () async {
      final r = rig(platform: RecorderPlatform.linux, missing: ['ffmpeg']);
      final can = await r.recorder.capabilities();
      expect(can.formats, [AudioFileFormat.wav]);
      expect(can.requirements, ['ffmpeg, for AAC, Opus and FLAC']);
      expect(r.backend.calls, ['startStream', 'cancel']);
      await expectLater(
        r.recorder.start(const AudioRecordingSettings()),
        throwsA(
          isA<MediaUnsupported>().having(
            (e) => e.message,
            'message',
            contains('offered are wav'),
          ),
        ),
      );
    });

    test('no microphone is unavailable with its code', () async {
      final r = rig(devices: []);
      final can = await r.recorder.capabilities();
      expect(can.available, isFalse);
      expect(can.code, MediaErrorCode.noDevice);
    });
  });

  group('a compressed recording', () {
    test('records, reports levels, pauses and gives the format as '
        'recorded', () async {
      final r = rig();
      final session = await r.recorder.start(
        const AudioRecordingSettings(channels: 2, sampleRate: 48000),
      );
      expect(r.backend.lastConfig!.encoder, AudioEncoder.aacLc);
      expect(r.backend.lastConfig!.numChannels, 2);
      final List<AudioLevel> levels = [];
      session.levels.listen(levels.add);
      r.backend
        ..emitAmplitude(-20)
        ..emitAmplitude(double.negativeInfinity);
      await Future<void>.delayed(Duration.zero);
      expect(levels.map((l) => l.dbfs), [-20, AudioLevel.floorDbfs]);

      await session.pause();
      expect(session.state, RecordingState.paused);
      r.backend.emitAmplitude(-10);
      await Future<void>.delayed(Duration.zero);
      expect(levels, hasLength(2), reason: 'no level while paused');
      await session.resume();
      expect(session.state, RecordingState.recording);

      final MediaRecording recording = await session.stop();
      expect(recording.source, isA<MediaFileSource>());
      expect(recording.mimeType, 'audio/mp4');
      // The header says what was recorded, not what was asked.
      expect(recording.channels, 1);
      expect(recording.sampleRate, 44100);
      expect(recording.duration.inMilliseconds, closeTo(1500, 30));
      expect(recording.sizeBytes, m4a.length);
      expect(
        await session.ended,
        const RecordingEnd(RecordingEndReason.stopped),
      );
      expect(session.samples, emitsDone);
      expect(r.backend.calls.sublist(r.backend.calls.length - 3), [
        'pause',
        'resume',
        'stop',
      ]);
    });

    test('the system pausing the take is followed', () async {
      final r = rig();
      final session = await r.recorder.start(const AudioRecordingSettings());
      r.backend.emitState(RecordState.pause);
      expect(session.state, RecordingState.paused);
      r.backend.emitState(RecordState.record);
      expect(session.state, RecordingState.recording);
      await session.cancel();
    });

    test('an interruption ends the session and keeps the file', () async {
      final r = rig();
      final session = await r.recorder.start(const AudioRecordingSettings());
      await r.backend.endBySystem(
        RecordStopReason.interruption,
        error: 'A call came in.',
      );
      final RecordingEnd end = await session.ended;
      expect(end.reason, RecordingEndReason.interrupted);
      expect(end.message, 'A call came in.');
      expect(session.state, RecordingState.stopped);
      final MediaRecording kept = await session.stop();
      expect(kept.mimeType, 'audio/mp4');
      expect(session.pause, throwsA(isA<MediaFailed>()));
      // The recorder is free for the next take.
      final again = await r.recorder.start(const AudioRecordingSettings());
      await again.cancel();
    });

    test('a lost device and a withdrawn permission are told apart', () async {
      final r = rig();
      var session = await r.recorder.start(const AudioRecordingSettings());
      await r.backend.endBySystem(RecordStopReason.routeChange);
      expect((await session.ended).reason, RecordingEndReason.deviceLost);
      session = await r.recorder.start(const AudioRecordingSettings());
      await r.backend.endBySystem(
        RecordStopReason.error,
        error: 'Microphone permission revoked',
      );
      expect(
        (await session.ended).reason,
        RecordingEndReason.permissionRevoked,
      );
    });

    test('cancel throws the take away', () async {
      final r = rig();
      final session = await r.recorder.start(const AudioRecordingSettings());
      await session.cancel();
      expect(r.host.files, isEmpty);
      expect((await session.ended).reason, RecordingEndReason.cancelled);
      expect(session.stop, throwsA(isA<MediaFailed>()));
    });
  });

  group('a WAV recording', () {
    test('is written from the raw samples, which the session hands '
        'out', () async {
      final r = rig();
      final session = await r.recorder.start(
        const AudioRecordingSettings(
          format: AudioFileFormat.wav,
          sampleRate: 16000,
        ),
      );
      expect(r.backend.calls.last, 'startStream');
      expect(r.backend.lastConfig!.encoder, AudioEncoder.pcm16bits);
      final List<AudioChunk> chunks = [];
      final List<AudioLevel> levels = [];
      session.samples.listen(chunks.add);
      session.levels.listen(levels.add);
      // 0.25 s of sound, cut by the platform in the middle of a sample.
      final Uint8List sound = tone(4000);
      r.backend
        ..emitBytes(Uint8List.sublistView(sound, 0, 3001))
        ..emitBytes(Uint8List.sublistView(sound, 3001));
      await Future<void>.delayed(Duration.zero);
      expect(chunks.map((c) => c.frames), [1500, 2500]);
      expect(chunks[1].start, const Duration(microseconds: 93750));
      expect(levels.single.dbfs, closeTo(-6.02, 0.01));

      final MediaRecording recording = await session.stop();
      expect(recording.mimeType, 'audio/wav');
      expect(recording.sampleRate, 16000);
      expect(recording.channels, 1);
      expect(recording.duration, const Duration(milliseconds: 250));
      final Uint8List file =
          r.host.files[(recording.source as MediaFileSource).path]!;
      expect(file.length, 44 + sound.length);
    });

    test('follows the platform when it adjusts the format', () async {
      final r = rig();
      final session = await r.recorder.start(
        const AudioRecordingSettings(format: AudioFileFormat.wav),
      );
      r.backend.adjustConfig(
        const RecordConfig(
          encoder: AudioEncoder.pcm16bits,
          sampleRate: 48000,
          numChannels: 2,
        ),
      );
      r.backend.emitBytes(tone(4800, channels: 2));
      final MediaRecording recording = await session.stop();
      expect([recording.sampleRate, recording.channels], [48000, 2]);
      expect(recording.duration, const Duration(milliseconds: 100));
    });

    test('in the browser it is held in memory', () async {
      final r = rig(platform: RecorderPlatform.web, browser: true);
      final session = await r.recorder.start(
        const AudioRecordingSettings(format: AudioFileFormat.wav),
      );
      r.backend.emitBytes(tone(441));
      final MediaRecording recording = await session.stop();
      expect(recording.source, isA<MediaBytesSource>());
      expect((recording.source as MediaBytesSource).mimeType, 'audio/wav');
      expect(recording.duration, const Duration(milliseconds: 10));
    });

    test('a system end keeps what arrived', () async {
      final r = rig();
      final session = await r.recorder.start(
        const AudioRecordingSettings(format: AudioFileFormat.wav),
      );
      r.backend.emitBytes(tone(4410));
      await r.backend.endBySystem(RecordStopReason.routeChange);
      expect((await session.ended).reason, RecordingEndReason.deviceLost);
      final MediaRecording kept = await session.stop();
      expect(kept.duration, const Duration(milliseconds: 100));
    });

    test('a system end with nothing recorded keeps nothing', () async {
      final r = rig();
      final session = await r.recorder.start(
        const AudioRecordingSettings(format: AudioFileFormat.wav),
      );
      await r.backend.endBySystem(RecordStopReason.error, error: 'broken');
      expect((await session.ended).reason, RecordingEndReason.failed);
      await expectLater(session.stop(), throwsA(isA<MediaFailed>()));
    });
  });

  group('start', () {
    test('refuses a second take, an absent device and an unoffered '
        'format', () async {
      final r = rig();
      final session = await r.recorder.start(const AudioRecordingSettings());
      await expectLater(
        r.recorder.start(const AudioRecordingSettings()),
        throwsA(isA<MediaFailed>()),
      );
      await session.cancel();
      await expectLater(
        r.recorder.start(
          const AudioRecordingSettings(
            device: MediaDevice(
              id: 'usb',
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
        r.recorder.start(
          const AudioRecordingSettings(format: AudioFileFormat.opus),
        ),
        throwsA(isA<MediaUnsupported>()),
      );
    });

    test('records from the device chosen', () async {
      final r = rig(
        devices: const [
          InputDevice(id: 'a', label: 'Built-in'),
          InputDevice(id: 'b', label: 'Headset'),
        ],
      );
      final devices = await r.recorder.devices();
      expect(devices.map((d) => d.label), ['Built-in', 'Headset']);
      final session = await r.recorder.start(
        AudioRecordingSettings(device: devices[1]),
      );
      expect(r.backend.lastConfig!.device!.id, 'b');
      await session.cancel();
    });

    test('a cancelled token stops every call', () async {
      final r = rig();
      final TomCancellationSource source = TomCancellationSource()
        ..cancel('user');
      for (final call in <Future<Object?> Function()>[
        () => r.recorder.capabilities(cancel: source.token),
        () => r.recorder.permission(cancel: source.token),
        () => r.recorder.devices(cancel: source.token),
        () => r.recorder.start(
          const AudioRecordingSettings(),
          cancel: source.token,
        ),
      ]) {
        await expectLater(call(), throwsA(isA<TomOperationCancelled>()));
      }
    });

    test('dispose cancels the open take and refuses what follows', () async {
      final r = rig();
      final session = await r.recorder.start(const AudioRecordingSettings());
      await r.recorder.dispose();
      expect((await session.ended).reason, RecordingEndReason.cancelled);
      expect(r.backend.disposed, isTrue);
      await expectLater(r.recorder.capabilities(), throwsA(isA<MediaFailed>()));
    });
  });

  group('the platform\'s errors become typed errors', () {
    Future<void> startFailing(Object error, Matcher matcher) async {
      final r = rig(platform: RecorderPlatform.linux);
      await r.recorder.capabilities();
      r.backend.startError = error;
      await expectLater(
        r.recorder.start(const AudioRecordingSettings()),
        throwsA(matcher),
      );
    }

    test('a missing program names it', () async {
      await startFailing(
        PlatformException(code: 'record', message: 'Cannot run ffmpeg'),
        isA<MediaUnavailable>().having(
          (e) => e.message,
          'message',
          contains('ffmpeg'),
        ),
      );
      await startFailing(
        const ProcessException('parecord', [], 'No such file or directory', 2),
        isA<MediaUnavailable>().having(
          (e) => e.message,
          'message',
          contains('pulseaudio-utils'),
        ),
      );
    });

    test(
      'a sound server that does not answer is not a missing program',
      () async {
        await startFailing(
          const ProcessException(
            'pactl',
            ['list', 'sources'],
            'Connection failure: Connection refused\n'
                'pa_context_connect() failed: Connection refused',
          ),
          isA<MediaUnavailable>().having(
            (e) => e.message,
            'message',
            allOf(contains('sound server'), isNot(contains('not installed'))),
          ),
        );
      },
    );

    test(
      'a program that ran and failed is a failure, not a missing one',
      () async {
        await startFailing(
          PlatformException(code: 'record', message: 'parecord exited (1)'),
          isA<MediaFailed>().having(
            (e) => e.detail,
            'detail',
            contains('parecord exited (1)'),
          ),
        );
      },
    );

    test('a refused permission, a missing device, anything else', () async {
      await startFailing(
        PlatformException(
          code: 'NotAllowedError',
          message: 'Permission denied',
        ),
        isA<MediaPermissionRefused>(),
      );
      await startFailing(
        const RecordResumeNoDeviceException(),
        isA<MediaNoDevice>(),
      );
      await startFailing(
        StateError('something broke'),
        isA<MediaFailed>().having(
          (e) => e.detail,
          'detail',
          contains('something broke'),
        ),
      );
    });
  });
}
