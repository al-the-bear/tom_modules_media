/// Every value of the model survives its JSON form, through real JSON text.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:tom_media_model/tom_media_model.dart';

/// [json] written as text and parsed again, as a file or a channel would.
JsonMap throughText(JsonMap json) =>
    (jsonDecode(jsonEncode(json)) as Map).cast<String, Object?>();

void main() {
  const microphone = MediaDevice(
    id: 'mic-1',
    label: 'Built-in',
    kind: MediaDeviceKind.microphone,
  );
  const camera = MediaDevice(
    id: 'cam-1',
    label: 'FaceTime HD',
    kind: MediaDeviceKind.camera,
  );

  group('media sources', () {
    test('a file, bytes and a URL round-trip and keep their kind', () {
      final sources = <MediaSource>[
        const MediaSource.file('/tmp/talk.m4a'),
        MediaSource.bytes(
          Uint8List.fromList([0, 1, 2, 255]),
          name: 'clip.webm',
          mimeType: 'video/webm',
        ),
        MediaSource.url(
          Uri.parse('blob:https://app/1234'),
          mimeType: 'video/webm',
        ),
      ];
      for (final source in sources) {
        final back = MediaSource.fromJson(throughText(source.toJson()));
        expect(back, source);
        expect(back.runtimeType, source.runtimeType);
        expect(back.hashCode, source.hashCode);
      }
    });

    test('a label names the file, the bytes and the URL', () {
      expect(const MediaSource.file('/tmp/talk.m4a').label, 'talk.m4a');
      expect(const MediaSource.file(r'C:\media\talk.m4a').label, 'talk.m4a');
      expect(MediaSource.bytes(Uint8List(3)).label, '3 bytes');
      expect(MediaSource.bytes(Uint8List(3), name: 'a.wav').label, 'a.wav');
      expect(
        MediaSource.url(Uri.parse('https://host/media/a.mp4')).label,
        'a.mp4',
      );
    });

    test('an unknown kind is refused by name', () {
      expect(
        () => MediaSource.fromJson({'kind': 'tape'}),
        throwsA(
          isA<MediaJsonException>().having(
            (e) => e.message,
            'message',
            contains('tape'),
          ),
        ),
      );
    });
  });

  group('audio', () {
    test('a format round-trips and converts frames and time', () {
      const format = PcmFormat(sampleRate: 48000, channels: 2);
      expect(PcmFormat.fromJson(throughText(format.toJson())), format);
      expect(format.durationOf(24000), const Duration(milliseconds: 500));
      expect(format.framesIn(const Duration(milliseconds: 250)), 12000);
      expect(PcmFormat.speech, const PcmFormat(sampleRate: 16000));
      expect(format.toString(), '48000 Hz, 2 ch');
    });

    test('a chunk round-trips with its samples to the bit', () {
      final chunk = AudioChunk(
        format: const PcmFormat(sampleRate: 16000, channels: 2),
        samples: Float32List.fromList([0, 0.25, -0.5, 1, -1, 0.125]),
        start: const Duration(milliseconds: 1500),
      );
      final back = AudioChunk.fromJson(throughText(chunk.toJson()));
      expect(back, chunk);
      expect(back.samples, chunk.samples);
      expect(back.frames, 3);
      expect(back.start, const Duration(milliseconds: 1500));
    });

    test('a chunk knows its frames, its time and where the next starts', () {
      final chunk = AudioChunk(
        format: const PcmFormat(sampleRate: 1000, channels: 2),
        samples: Float32List(2000),
        start: const Duration(seconds: 3),
      );
      expect(chunk.frames, 1000);
      expect(chunk.duration, const Duration(seconds: 1));
      expect(chunk.end, const Duration(seconds: 4));
    });

    test('channels are taken apart and mixed to mono', () {
      final chunk = AudioChunk(
        format: const PcmFormat(sampleRate: 8000, channels: 2),
        samples: Float32List.fromList([1, 0, 0.5, -0.5, -1, 1]),
      );
      expect(chunk.channel(0), [1, 0.5, -1]);
      expect(chunk.channel(1), [0, -0.5, 1]);
      expect(() => chunk.channel(2), throwsRangeError);
      final mono = chunk.toMono();
      expect(mono.format, const PcmFormat(sampleRate: 8000));
      expect(mono.samples, [0.5, 0, 0]);
      expect(identical(mono.toMono(), mono), isTrue);
    });

    test('16-bit bytes become samples and back, clipped at full scale', () {
      final bytes = Uint8List.fromList([0, 0, 0, 64, 0, 128, 255, 127]);
      final chunk = AudioChunk.fromInt16Bytes(
        bytes,
        format: const PcmFormat(sampleRate: 16000),
      );
      expect(chunk.samples[0], 0);
      expect(chunk.samples[1], 0.5);
      expect(chunk.samples[2], -1);
      expect(chunk.samples[3], closeTo(1, 0.0001));
      expect(chunk.toInt16Bytes(), bytes);
      final loud = AudioChunk(
        format: const PcmFormat(sampleRate: 16000),
        samples: Float32List.fromList([2, -2]),
      );
      expect(loud.toInt16Bytes(), [255, 127, 0, 128]);
    });

    test('samples that are not whole frames are refused', () {
      final json = AudioChunk(
        format: const PcmFormat(sampleRate: 16000),
        samples: Float32List(3),
      ).toJson();
      json['format'] = const PcmFormat(sampleRate: 16000, channels: 2).toJson();
      expect(
        () => AudioChunk.fromJson(throughText(json)),
        throwsA(isA<MediaJsonException>()),
      );
    });

    test('file formats carry their extension and type', () {
      expect(AudioFileFormat.aacLc.extension, 'm4a');
      expect(AudioFileFormat.wav.mimeType, 'audio/wav');
      expect(AudioFileFormat.values, hasLength(4));
    });
  });

  group('frames and facts', () {
    test('a frame round-trips', () {
      final frame = MediaFrame(
        time: const Duration(milliseconds: 3367),
        width: 320,
        height: 240,
        bytes: Uint8List.fromList([255, 216, 255, 217]),
        exact: false,
      );
      final back = MediaFrame.fromJson(throughText(frame.toJson()));
      expect(back, frame);
      expect(back.format, MediaImageFormat.jpeg);
      expect(back.exact, isFalse);
      expect(MediaImageFormat.png.mimeType, 'image/png');
    });

    test('facts round-trip, the unknown ones left out', () {
      const full = MediaInfo(
        hasAudio: true,
        hasVideo: true,
        duration: Duration(seconds: 10),
        container: 'mp4',
        sizeBytes: 123456,
        audioCodec: 'aac',
        sampleRate: 44100,
        channels: 2,
        videoCodec: 'h264',
        width: 1280,
        height: 720,
        frameRate: 29.97,
      );
      expect(MediaInfo.fromJson(throughText(full.toJson())), full);
      const bare = MediaInfo(hasAudio: true, hasVideo: false);
      expect(bare.toJson(), {'hasAudio': true, 'hasVideo': false});
      expect(MediaInfo.fromJson(throughText(bare.toJson())), bare);
      expect(bare == full, isFalse);
    });

    test('a whole frame rate written as an integer is read as a double', () {
      final info = MediaInfo.fromJson({
        'hasAudio': false,
        'hasVideo': true,
        'frameRate': 30,
      });
      expect(info.frameRate, 30.0);
    });
  });

  group('recording', () {
    test('devices and settings round-trip', () {
      expect(
        MediaDevice.fromJson(throughText(microphone.toJson())),
        microphone,
      );
      const audio = AudioRecordingSettings(
        format: AudioFileFormat.flac,
        sampleRate: 48000,
        channels: 2,
        bitRate: 128000,
        device: microphone,
      );
      expect(
        AudioRecordingSettings.fromJson(throughText(audio.toJson())),
        audio,
      );
      const video = VideoRecordingSettings(
        width: 1920,
        height: 1080,
        frameRate: 30,
        withAudio: false,
        camera: camera,
        microphone: microphone,
      );
      expect(
        VideoRecordingSettings.fromJson(throughText(video.toJson())),
        video,
      );
    });

    test('the defaults are AAC-LC mono and 1280×720 with sound', () {
      const audio = AudioRecordingSettings();
      expect(audio.format, AudioFileFormat.aacLc);
      expect(audio.channels, 1);
      expect(audio.device, isNull);
      expect(
        AudioRecordingSettings.fromJson(throughText(audio.toJson())),
        audio,
      );
      const video = VideoRecordingSettings();
      expect((video.width, video.height, video.withAudio), (1280, 720, true));
      expect(
        VideoRecordingSettings.fromJson(throughText(video.toJson())),
        video,
      );
    });

    test('a recording says what was recorded', () {
      const recording = MediaRecording(
        source: MediaSource.file('/tmp/rec.mp4'),
        duration: Duration(seconds: 12),
        mimeType: 'video/mp4',
        sizeBytes: 9000000,
        sampleRate: 44100,
        channels: 1,
        width: 1280,
        height: 720,
      );
      final back = MediaRecording.fromJson(throughText(recording.toJson()));
      expect(back, recording);
      expect(back.isVideo, isTrue);
      const sound = MediaRecording(
        source: MediaSource.file('/tmp/rec.m4a'),
        duration: Duration(seconds: 3),
        mimeType: 'audio/mp4',
      );
      expect(sound.isVideo, isFalse);
      expect(MediaRecording.fromJson(throughText(sound.toJson())), sound);
    });

    test('a level round-trips and reads on a meter', () {
      const level = AudioLevel(dbfs: -30, at: Duration(milliseconds: 400));
      expect(AudioLevel.fromJson(throughText(level.toJson())), level);
      expect(level.meter(), 0.5);
      expect(const AudioLevel(dbfs: 0, at: Duration.zero).meter(), 1);
      expect(
        const AudioLevel(dbfs: AudioLevel.floorDbfs, at: Duration.zero).meter(),
        0,
      );
      expect(level.meter(range: 120), 0.75);
    });
  });

  group('analysis results', () {
    test('spans, turns and events round-trip', () {
      const span = TimeSpan(Duration(seconds: 1), Duration(seconds: 4));
      expect(TimeSpan.fromJson(throughText(span.toJson())), span);
      expect(span.duration, const Duration(seconds: 3));
      const turn = SpeakerTurn(span: span, speaker: 'S1');
      expect(SpeakerTurn.fromJson(throughText(turn.toJson())), turn);
      const event = SoundEvent(name: 'Speech', probability: 0.86);
      expect(SoundEvent.fromJson(throughText(event.toJson())), event);
      expect(event.toString(), 'Speech 86 %');
    });

    test('spans overlap by the time they share', () {
      const a = TimeSpan(Duration(seconds: 1), Duration(seconds: 4));
      expect(
        a.overlap(const TimeSpan(Duration(seconds: 3), Duration(seconds: 9))),
        const Duration(seconds: 1),
      );
      expect(
        a.overlap(const TimeSpan(Duration(seconds: 4), Duration(seconds: 9))),
        Duration.zero,
      );
      expect(
        a.overlap(const TimeSpan(Duration.zero, Duration(seconds: 10))),
        const Duration(seconds: 3),
      );
    });

    test('loudness round-trips, undefined figures left out', () {
      const loudness = Loudness(
        integrated: -23,
        shortTermMax: -21.5,
        range: 6.4,
      );
      expect(Loudness.fromJson(throughText(loudness.toJson())), loudness);
      const none = Loudness();
      expect(none.toJson(), isEmpty);
      expect(Loudness.fromJson(throughText(none.toJson())), none);
    });

    test('a waveform and a spectrogram round-trip', () {
      final waveform = Waveform(
        min: Float32List.fromList([-0.5, -1, 0]),
        max: Float32List.fromList([0.5, 0.75, 0]),
        duration: const Duration(seconds: 30),
      );
      final wave = Waveform.fromJson(throughText(waveform.toJson()));
      expect(wave, waveform);
      expect(wave.length, 3);
      final spectrogram = Spectrogram(
        columns: [
          Float32List.fromList([-80, -40, -20]),
          Float32List.fromList([-60, -30, -10]),
        ],
        bands: 3,
        minHz: 50,
        maxHz: 24000,
        duration: const Duration(seconds: 30),
      );
      final back = Spectrogram.fromJson(throughText(spectrogram.toJson()));
      expect(back, spectrogram);
      expect(back.columns[1], [-60, -30, -10]);
    });

    test('a spectrogram whose levels are not whole columns is refused', () {
      final json = Spectrogram(
        columns: [Float32List(3)],
        bands: 3,
        minHz: 50,
        maxHz: 8000,
        duration: Duration.zero,
      ).toJson();
      json['bands'] = 2;
      expect(
        () => Spectrogram.fromJson(throughText(json)),
        throwsA(isA<MediaJsonException>()),
      );
    });

    test('an analysis round-trips with and without its displays', () {
      final full = AudioAnalysis(
        duration: const Duration(seconds: 42),
        peakDbfs: -5.5,
        rmsDbfs: -26.1,
        truePeakDbtp: -5.1,
        loudness: const Loudness(integrated: -25.3, range: 6.4),
        waveform: Waveform(
          min: Float32List.fromList([-1]),
          max: Float32List.fromList([1]),
          duration: const Duration(seconds: 42),
        ),
        spectrogram: Spectrogram(
          columns: [
            Float32List.fromList([-10, -20]),
          ],
          bands: 2,
          minHz: 50,
          maxHz: 24000,
          duration: const Duration(seconds: 42),
        ),
      );
      expect(AudioAnalysis.fromJson(throughText(full.toJson())), full);
      const bare = AudioAnalysis(
        duration: Duration(seconds: 1),
        peakDbfs: -20,
        rmsDbfs: -23,
        loudness: Loudness(),
      );
      expect(AudioAnalysis.fromJson(throughText(bare.toJson())), bare);
      expect(bare.toJson().containsKey('waveform'), isFalse);
    });
  });

  group('music figures', () {
    test('a key reads and writes its name, sharps for flats', () {
      expect(MusicKey.parse('A#m'), const MusicKey(10, MusicMode.minor));
      expect(MusicKey.parse('Bbm'), const MusicKey(10, MusicMode.minor));
      expect(MusicKey.parse('C').name, 'C');
      expect(const MusicKey(1, MusicMode.minor).name, 'C#m');
      expect(() => MusicKey.parse('H'), throwsA(isA<MediaJsonException>()));
    });

    test('the relative key has the same notes in the other mode', () {
      expect(MusicKey.parse('C').relative, MusicKey.parse('Am'));
      expect(MusicKey.parse('Am').relative, MusicKey.parse('C'));
      expect(MusicKey.parse('F#m').relative, MusicKey.parse('A'));
    });

    test('a key names its tonic and mode in JSON and refuses others', () {
      final key = MusicKey.parse('D#m');
      expect(key.toJson(), {'tonic': 'D#', 'mode': 'minor'});
      expect(MusicKey.fromJson(throughText(key.toJson())), key);
      expect(
        () => MusicKey.fromJson({'tonic': 'X', 'mode': 'minor'}),
        throwsA(isA<MediaJsonException>()),
      );
      expect(
        () => MusicKey.fromJson({'tonic': 'C', 'mode': 'dorian'}),
        throwsA(isA<MediaJsonException>()),
      );
    });

    test('a music analysis round-trips with and without its figures', () {
      final full = MusicAnalysis(
        duration: const Duration(seconds: 30),
        tempo: const MusicTempo(bpm: 84.2, alternative: 168.4, confidence: 0.4),
        key: MusicKeyEstimate(
          key: MusicKey.parse('A#m'),
          alternative: MusicKey.parse('C#'),
        ),
      );
      expect(MusicAnalysis.fromJson(throughText(full.toJson())), full);
      const none = MusicAnalysis(duration: Duration(seconds: 3));
      expect(MusicAnalysis.fromJson(throughText(none.toJson())), none);
      expect(none.toJson().keys, ['durationMs']);
      expect(full.toString(), contains('84.2'));
      expect(full.key.toString(), 'A#m (or C#)');
    });

    test('a key estimate carries its confidence through JSON, and none '
        'when it has none', () {
      final MusicKeyEstimate sure = MusicKeyEstimate(
        key: MusicKey.parse('Am'),
        alternative: MusicKey.parse('C'),
        confidence: 0.47,
      );
      expect(sure.toJson()['confidence'], 0.47);
      expect(MusicKeyEstimate.fromJson(throughText(sure.toJson())), sure);
      final MusicKeyEstimate plain = MusicKeyEstimate(
        key: MusicKey.parse('Am'),
        alternative: MusicKey.parse('C'),
      );
      expect(plain.toJson().containsKey('confidence'), isFalse);
      expect(MusicKeyEstimate.fromJson(throughText(plain.toJson())), plain);
      expect(plain, isNot(sure));
      // JSON written before the field existed still reads.
      expect(
        MusicKeyEstimate.fromJson({
          'key': MusicKey.parse('Am').toJson(),
          'alternative': MusicKey.parse('C').toJson(),
        }).confidence,
        isNull,
      );
    });
  });

  group('progress, capability and errors', () {
    test('progress round-trips and gives a fraction when the total is '
        'known', () {
      const progress = MediaProgress(
        done: Duration(seconds: 15),
        total: Duration(minutes: 1),
        note: 'decoding',
      );
      expect(MediaProgress.fromJson(throughText(progress.toJson())), progress);
      expect(progress.fraction, 0.25);
      expect(const MediaProgress(done: Duration(seconds: 3)).fraction, isNull);
      expect(
        const MediaProgress(
          done: Duration(seconds: 9),
          total: Duration(seconds: 3),
        ).fraction,
        1,
      );
      expect(
        const MediaProgress(done: Duration.zero, total: Duration.zero).fraction,
        isNull,
      );
    });

    test('an available capability has no reason and ensures nothing', () {
      const capability = MediaCapability.available();
      expect(capability.available, isTrue);
      expect(capability.reason, isNull);
      expect(capability.toException(), isNull);
      capability.ensure();
      expect(
        MediaCapability.fromJson(throughText(capability.toJson())),
        capability,
      );
    });

    test('an unavailable capability says why and throws its typed error', () {
      const capability = MediaCapability.unavailable(
        'Sound events are not available in a browser.',
      );
      expect(capability.available, isFalse);
      expect(capability.code, MediaErrorCode.unavailable);
      expect(
        capability.ensure,
        throwsA(
          isA<MediaUnavailable>().having(
            (e) => e.message,
            'message',
            'Sound events are not available in a browser.',
          ),
        ),
      );
      expect(
        MediaCapability.fromJson(throughText(capability.toJson())),
        capability,
      );
    });

    test('every code gives its own error type from a capability', () {
      final types = {
        for (final code in MediaErrorCode.values)
          code: MediaCapability.unavailable(
            'why',
            code: code,
          ).toException().runtimeType,
      };
      expect(types, {
        MediaErrorCode.permissionRefused: MediaPermissionRefused,
        MediaErrorCode.noDevice: MediaNoDevice,
        MediaErrorCode.unsupported: MediaUnsupported,
        MediaErrorCode.unavailable: MediaUnavailable,
        MediaErrorCode.failed: MediaFailed,
      });
    });

    test('every error round-trips with its type, message and detail', () {
      const errors = <MediaException>[
        MediaPermissionRefused('The microphone was refused.'),
        MediaNoDevice('No camera.'),
        MediaUnsupported(
          'This platform cannot read this file.',
          detail: 'AVFoundation finds no track',
        ),
        MediaUnavailable('Needs ffmpeg.'),
        MediaFailed('The recording stopped.', detail: 'error -12785'),
      ];
      for (final error in errors) {
        final back = MediaException.fromJson(throughText(error.toJson()));
        expect(back, error);
        expect(back.runtimeType, error.runtimeType);
        expect(back.code, error.code);
      }
      expect(
        errors[2].toString(),
        'MediaUnsupported: This platform cannot read this file. '
        '(AVFoundation finds no track)',
      );
      expect(errors.map((e) => e.code).toSet(), MediaErrorCode.values.toSet());
    });

    test('an error is an Exception a switch can exhaust', () {
      String kind(MediaException error) => switch (error) {
        MediaPermissionRefused() => 'permission',
        MediaNoDevice() => 'device',
        MediaUnsupported() => 'unsupported',
        MediaUnavailable() => 'unavailable',
        MediaFailed() => 'failed',
      };
      expect(kind(const MediaNoDevice('none')), 'device');
      expect(const MediaFailed('x'), isA<Exception>());
    });
  });

  group('reading JSON names what is wrong', () {
    test('a missing key', () {
      expect(
        () => PcmFormat.fromJson({'channels': 1}),
        throwsA(
          isA<MediaJsonException>().having(
            (e) => e.message,
            'message',
            'missing "sampleRate"',
          ),
        ),
      );
    });

    test('a key of the wrong type', () {
      expect(
        () => MediaDevice.fromJson({'id': 7, 'label': 'x', 'kind': 'camera'}),
        throwsA(
          isA<MediaJsonException>().having(
            (e) => e.message,
            'message',
            '"id" is int, expected String',
          ),
        ),
      );
    });

    test('an unknown enum name, with the names there are', () {
      expect(
        () => MediaDevice.fromJson({'id': 'a', 'label': 'x', 'kind': 'radio'}),
        throwsA(
          isA<MediaJsonException>().having(
            (e) => e.message,
            'message',
            allOf(contains('radio'), contains('microphone, camera')),
          ),
        ),
      );
    });

    test('data that is not base64', () {
      expect(
        () => MediaSource.fromJson({'kind': 'bytes', 'bytes': '***'}),
        throwsA(isA<MediaJsonException>()),
      );
      expect(const MediaJsonException('x'), isA<FormatException>());
    });
  });

  test('the cancellation token of tom_basics is exported', () {
    final source = TomCancellationSource();
    final TomCancellationToken token = source.token;
    expect(token.isCancelled, isFalse);
    source.cancel('stop');
    expect(token.isCancelled, isTrue);
    expect(TomCancellationToken.none.isCancelled, isFalse);
  });
}
