import 'dart:math' as math;
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:tom_media_analysis_dart/tom_media_analysis_dart.dart';

/// [seconds] of a sine of [hz] at [amplitude] (1 is full scale) in every
/// channel of [format], with [phase] in radians; [silentChannels] are left
/// at zero.
Float32List sine(
  PcmFormat format,
  double seconds, {
  double hz = 1000,
  double amplitude = 1,
  double phase = 0,
  Set<int> silentChannels = const {},
}) {
  final int frames = (seconds * format.sampleRate).round();
  final Float32List out = Float32List(frames * format.channels);
  for (int i = 0; i < frames; i++) {
    final double x =
        amplitude * math.sin(2 * math.pi * hz * i / format.sampleRate + phase);
    for (int c = 0; c < format.channels; c++) {
      if (!silentChannels.contains(c)) out[i * format.channels + c] = x;
    }
  }
  return out;
}

double fromDb(double db) => math.pow(10, db / 20).toDouble();

/// Feeds [samples] to [analyzer] in chunks of 4096 frames.
AudioAnalysis analyze(
  DartSignalAnalyzer analyzer,
  PcmFormat format,
  Float32List samples,
) {
  final int step = 4096 * format.channels;
  for (int at = 0; at < samples.length; at += step) {
    analyzer.add(
      AudioChunk(
        format: format,
        samples: Float32List.sublistView(
          samples,
          at,
          math.min(samples.length, at + step),
        ),
      ),
    );
  }
  return analyzer.finish();
}

void main() {
  const PcmFormat mono48 = PcmFormat(sampleRate: 48000);
  const PcmFormat stereo48 = PcmFormat(sampleRate: 48000, channels: 2);

  group('EBU R128 loudness (EBU Tech 3341)', () {
    test('a 1 kHz tone at -20 dBFS in mono reads -23.0 LUFS', () {
      final AudioAnalysis a = analyze(
        DartSignalAnalyzer(),
        mono48,
        sine(mono48, 20, amplitude: fromDb(-20)),
      );
      expect(a.loudness.integrated, closeTo(-23.0, 0.1));
      expect(a.loudness.shortTermMax, closeTo(-23.0, 0.1));
      expect(a.loudness.range, closeTo(0, 0.1));
    });

    test('Tech 3341 case 1: the stereo tone at -23 dBFS reads -23.0', () {
      final AudioAnalysis a = analyze(
        DartSignalAnalyzer(),
        stereo48,
        sine(stereo48, 20, amplitude: fromDb(-23)),
      );
      expect(a.loudness.integrated, closeTo(-23.0, 0.1));
    });

    test('Tech 3341 case 2: the stereo tone at -33 dBFS reads -33.0', () {
      final AudioAnalysis a = analyze(
        DartSignalAnalyzer(),
        stereo48,
        sine(stereo48, 20, amplitude: fromDb(-33)),
      );
      expect(a.loudness.integrated, closeTo(-33.0, 0.1));
    });

    test('the same at 44.1 kHz and 16 kHz: the filter follows the rate', () {
      for (final int rate in [44100, 16000]) {
        final PcmFormat format = PcmFormat(sampleRate: rate, channels: 2);
        final AudioAnalysis a = analyze(
          DartSignalAnalyzer(),
          format,
          sine(format, 20, amplitude: fromDb(-23)),
        );
        expect(a.loudness.integrated, closeTo(-23.0, 0.1), reason: '$rate');
      }
    });

    test('Tech 3341 case 3: the relative gate leaves out the quiet part', () {
      // 10 s at -36, 60 s at -23, 10 s at -36 dBFS: -23.0 LUFS.
      final Float32List samples = Float32List.fromList([
        ...sine(stereo48, 10, amplitude: fromDb(-36)),
        ...sine(stereo48, 60, amplitude: fromDb(-23)),
        ...sine(stereo48, 10, amplitude: fromDb(-36)),
      ]);
      final AudioAnalysis a = analyze(DartSignalAnalyzer(), stereo48, samples);
      expect(a.loudness.integrated, closeTo(-23.0, 0.1));
    });

    test('Tech 3341 case 4: the absolute gate leaves out -72 dBFS', () {
      final Float32List samples = Float32List.fromList([
        ...sine(stereo48, 10, amplitude: fromDb(-72)),
        ...sine(stereo48, 10, amplitude: fromDb(-36)),
        ...sine(stereo48, 60, amplitude: fromDb(-23)),
        ...sine(stereo48, 10, amplitude: fromDb(-36)),
        ...sine(stereo48, 10, amplitude: fromDb(-72)),
      ]);
      final AudioAnalysis a = analyze(DartSignalAnalyzer(), stereo48, samples);
      expect(a.loudness.integrated, closeTo(-23.0, 0.1));
    });

    test('Tech 3342 case 1: -20 then -30 LUFS gives a range of 10 LU', () {
      final Float32List samples = Float32List.fromList([
        ...sine(stereo48, 20, amplitude: fromDb(-20)),
        ...sine(stereo48, 20, amplitude: fromDb(-30)),
      ]);
      final AudioAnalysis a = analyze(DartSignalAnalyzer(), stereo48, samples);
      expect(a.loudness.range, closeTo(10, 0.1));
    });

    test('Tech 3342 case 3: -40 then -20 LUFS gives 20 LU', () {
      final Float32List samples = Float32List.fromList([
        ...sine(stereo48, 20, amplitude: fromDb(-40)),
        ...sine(stereo48, 20, amplitude: fromDb(-20)),
      ]);
      final AudioAnalysis a = analyze(DartSignalAnalyzer(), stereo48, samples);
      expect(a.loudness.range, closeTo(20, 0.1));
    });

    test('each channel is measured before any mix-down', () {
      // A tone in the left channel only: the channel's own loudness, 3 LU
      // below the same tone in both (a mono mix would read 6 dB below).
      final AudioAnalysis left = analyze(
        DartSignalAnalyzer(),
        stereo48,
        sine(stereo48, 20, amplitude: fromDb(-23), silentChannels: {1}),
      );
      expect(left.loudness.integrated, closeTo(-26.0, 0.1));
      // Opposite phases cancel in a mix and are measured in full here.
      final Float32List opposite = sine(stereo48, 20, amplitude: fromDb(-23));
      for (int i = 1; i < opposite.length; i += 2) {
        opposite[i] = -opposite[i];
      }
      final AudioAnalysis a = analyze(DartSignalAnalyzer(), stereo48, opposite);
      expect(a.loudness.integrated, closeTo(-23.0, 0.1));
    });

    test('5.1 leaves out the LFE and weighs the surrounds 1.41', () {
      expect(EbuR128Meter.weightsFor(6), [1, 1, 1, 0, 1.41, 1.41]);
      const PcmFormat surround = PcmFormat(sampleRate: 48000, channels: 6);
      final AudioAnalysis lfe = analyze(
        DartSignalAnalyzer(),
        surround,
        sine(surround, 5, silentChannels: {0, 1, 2, 4, 5}),
      );
      expect(lfe.loudness.integrated, isNull);
    });

    test('silence and sound under 3 s have no figures', () {
      final AudioAnalysis silent = analyze(
        DartSignalAnalyzer(),
        mono48,
        Float32List(48000 * 5),
      );
      expect(silent.loudness.integrated, isNull);
      expect(silent.loudness.range, isNull);
      expect(silent.peakDbfs, EbuR128Meter.floorDb);
      expect(silent.rmsDbfs, EbuR128Meter.floorDb);
      final AudioAnalysis short = analyze(
        DartSignalAnalyzer(),
        mono48,
        sine(mono48, 2, amplitude: fromDb(-20)),
      );
      expect(short.loudness.integrated, closeTo(-23.0, 0.1));
      expect(short.loudness.shortTermMax, isNull);
    });
  });

  group('peak, RMS and true peak', () {
    test('a sine has its peak at its amplitude and its RMS 3 dB below', () {
      final AudioAnalysis a = analyze(
        DartSignalAnalyzer(),
        mono48,
        sine(mono48, 1, amplitude: fromDb(-6), hz: 997),
      );
      expect(a.peakDbfs, closeTo(-6, 0.01));
      expect(a.rmsDbfs, closeTo(-9.01, 0.01));
      expect(a.duration, const Duration(seconds: 1));
    });

    test('a quarter-rate sine between its samples: the true peak finds it', () {
      // Samples at 45 degrees read 0.707 (-3 dBFS); the wave reaches 1.
      final AudioAnalysis a = analyze(
        DartSignalAnalyzer(),
        mono48,
        sine(mono48, 1, hz: 12000, phase: math.pi / 4, amplitude: 0.5),
      );
      expect(a.peakDbfs, closeTo(-9.03, 0.01));
      // EBU Tech 3341's tolerance for the true peak: +0.2 / -0.4 dB.
      expect(a.truePeakDbtp, inInclusiveRange(-6.02 - 0.4, -6.02 + 0.2));
    });

    test('the true peak is never below the sample peak', () {
      final TruePeakMeter meter = TruePeakMeter(mono48)
        ..add(Float32List.fromList([0, 0, 0.9, 0, 0]));
      // 0.9 as a Float32 is 0.899999976.
      expect(meter.peak, greaterThanOrEqualTo(0.9 - 1e-6));
    });

    test('Tech 3341 case 19: a 1 kHz sine at -20 dBFS reads -20 dBTP', () {
      final AudioAnalysis a = analyze(
        DartSignalAnalyzer(),
        stereo48,
        sine(stereo48, 1, amplitude: fromDb(-20)),
      );
      expect(a.truePeakDbtp, inInclusiveRange(-20.4, -19.8));
    });

    test('truePeak: false leaves it out', () {
      final AudioAnalysis a = analyze(
        DartSignalAnalyzer(truePeak: false),
        mono48,
        sine(mono48, 1),
      );
      expect(a.truePeakDbtp, isNull);
    });
  });

  group('waveform and spectrogram sized for display', () {
    test('an expected length gives exactly the buckets asked for', () {
      final AudioAnalysis a = analyze(
        DartSignalAnalyzer(
          expected: const Duration(seconds: 10),
          waveformBuckets: 100,
          spectrogramColumns: 50,
        ),
        mono48,
        sine(mono48, 10, amplitude: 0.5),
      );
      expect(a.waveform!.min.length, 100);
      expect(a.waveform!.max.every((double v) => v > 0.49), isTrue);
      expect(a.waveform!.min.every((double v) => v < -0.49), isTrue);
      expect(a.spectrogram!.columns.length, inInclusiveRange(50, 51));
      expect(a.spectrogram!.duration, const Duration(seconds: 10));
    });

    test('an unknown length stays between the number and twice it', () {
      for (final double seconds in [3.0, 60.0, 600.0]) {
        final DartSignalAnalyzer analyzer = DartSignalAnalyzer(
          waveformBuckets: 200,
          spectrogramColumns: 100,
          truePeak: false,
        );
        const PcmFormat format = PcmFormat(sampleRate: 8000);
        final AudioAnalysis a = analyze(
          analyzer,
          format,
          sine(format, seconds, hz: 440, amplitude: 0.5),
        );
        expect(a.waveform!.min.length, inInclusiveRange(200, 400));
        // 3 s hold only 43 FFT frames at 8 kHz: one column each.
        expect(
          a.spectrogram!.columns.length,
          seconds < 10 ? 43 : inInclusiveRange(100, 200),
        );
      }
    });

    test('a waveform holds the minimum and maximum over all channels', () {
      final Float32List samples = Float32List(2 * 4800);
      samples[100] = 0.8; // left
      samples[201] = -0.6; // right
      final AudioAnalysis a = analyze(
        DartSignalAnalyzer(
          expected: const Duration(milliseconds: 100),
          waveformBuckets: 10,
        ),
        stereo48,
        samples,
      );
      expect(a.waveform!.max.first, closeTo(0.8, 1e-6));
      expect(a.waveform!.min.first, closeTo(-0.6, 1e-6));
      expect(a.waveform!.max.last, 0);
    });

    test('the spectrogram\'s loudest band holds the tone', () {
      final AudioAnalysis a = analyze(
        DartSignalAnalyzer(spectrogramBands: 32),
        mono48,
        sine(mono48, 2, hz: 1000, amplitude: 0.5),
      );
      final Spectrogram s = a.spectrogram!;
      expect(s.bands, 32);
      expect(s.minHz, 50);
      expect(s.maxHz, 24000);
      final Float32List column = s.columns[s.columns.length ~/ 2];
      int loudest = 0;
      for (int b = 1; b < column.length; b++) {
        if (column[b] > column[loudest]) loudest = b;
      }
      double edge(int band) => 50 * math.pow(24000 / 50, band / 32).toDouble();
      expect(1000, inInclusiveRange(edge(loudest), edge(loudest + 1)));
    });

    test('zero buckets or columns leave them out', () {
      final AudioAnalysis a = analyze(
        DartSignalAnalyzer(waveformBuckets: 0, spectrogramColumns: 0),
        mono48,
        sine(mono48, 1),
      );
      expect(a.waveform, isNull);
      expect(a.spectrogram, isNull);
    });

    test('a sound shorter than one FFT frame still has a column', () {
      final AudioAnalysis a = analyze(
        DartSignalAnalyzer(),
        mono48,
        sine(mono48, 0.01),
      );
      expect(a.spectrogram!.columns, hasLength(1));
    });
  });

  group('the stream', () {
    test('analyze runs the interface\'s helper over a stream', () async {
      final AudioAnalysis a = await DartSignalAnalyzer().analyze(
        Stream.fromIterable([
          for (int s = 0; s < 4; s++)
            AudioChunk(
              format: mono48,
              samples: sine(mono48, 1, amplitude: fromDb(-20)),
              start: Duration(seconds: s),
            ),
        ]),
      );
      expect(a.duration, const Duration(seconds: 4));
      expect(a.loudness.integrated, closeTo(-23, 0.1));
    });

    test('a sample that is not a number is refused', () {
      expect(
        () => DartSignalAnalyzer().add(
          AudioChunk(format: mono48, samples: Float32List(8)..[3] = double.nan),
        ),
        throwsA(
          isA<ArgumentError>().having(
            (ArgumentError e) => e.message,
            'message',
            contains('sample 3'),
          ),
        ),
      );
    });

    test('a chunk of another format is refused', () {
      final DartSignalAnalyzer analyzer = DartSignalAnalyzer()
        ..add(AudioChunk(format: mono48, samples: Float32List(480)));
      expect(
        () => analyzer.add(
          AudioChunk(format: stereo48, samples: Float32List(960)),
        ),
        throwsArgumentError,
      );
    });

    test('nothing added gives an empty result; finish only once', () async {
      final DartSignalAnalyzer analyzer = DartSignalAnalyzer();
      expect((await analyzer.capabilities()).available, isTrue);
      final AudioAnalysis a = analyzer.finish();
      expect(a.duration, Duration.zero);
      expect(a.waveform, isNull);
      expect(analyzer.finish, throwsStateError);
      expect(
        () => analyzer.add(AudioChunk(format: mono48, samples: Float32List(4))),
        throwsStateError,
      );
    });

    test('the result is JSON and reads back', () {
      final AudioAnalysis a = analyze(
        DartSignalAnalyzer(waveformBuckets: 20, spectrogramColumns: 10),
        mono48,
        sine(mono48, 4, amplitude: fromDb(-20)),
      );
      final AudioAnalysis back = AudioAnalysis.fromJson(a.toJson());
      expect(back.loudness.integrated, a.loudness.integrated);
      expect(back.waveform!.min.length, a.waveform!.min.length);
      expect(back.spectrogram!.columns.length, a.spectrogram!.columns.length);
    });
  });
}
