/// The extraction check: sound and frames out of every fixture and two
/// recordings, verified by the 440 Hz tone, sample-exact ranges and the
/// frame numbers the pictures carry. It takes the extractor as the
/// `tom_media_extract` interface, so a host checks whichever implementation
/// it has.
library;

import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:tom_media_extract/tom_media_extract.dart';

import '../report.dart';
import 'fixtures.dart';
import 'signal.dart';

/// What the extraction check found: a report per file (under its name, with
/// the extractor's capabilities under `capabilities` and the failures under
/// `failures`), and one line per bound missed.
final class ExtractionCheck implements DemoCheckResult {
  @override
  final Map<String, Object?> report = {};
  @override
  final List<String> failures = [];
}

/// Whether this platform is expected to refuse [file], and why.
bool _mayRefuse(String file, MediaException error) {
  final bool apple =
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.iOS);
  final String detail = '${error.detail}';
  // Apple's AVFoundation opens no WebM and no Matroska
  // (`media_measurements.md` §3).
  if (apple && (file.endsWith('.webm') || file.endsWith('.mkv'))) return true;
  // GStreamer without its libav and bad plug-ins names what is missing.
  if (detail.contains('missing a plug-in') || detail.contains('missing')) {
    return true;
  }
  // AMR sound: not every platform decodes it.
  if (file == 'recorded_android.mp4') return true;
  return false;
}

/// Runs the extraction check with [extractor] over [extractFixtures]: each
/// file's facts, its sound whole and in neighbouring ranges, exact and key
/// frames and a strip of thumbnails. A refusal the platform is known for
/// (Apple and WebM, a missing GStreamer plug-in, AMR sound) is reported,
/// not failed. [log] is told each file and step as it starts.
Future<ExtractionCheck> runExtractionCheck(
  MediaExtractor extractor, {
  void Function(String line)? log,
}) async {
  final ExtractionCheck check = ExtractionCheck();
  final ExtractorCapabilities can = await extractor.capabilities();
  check.report['capabilities'] = can.toJson();
  for (final String file in extractFixtures) {
    final Map<String, Object?> out = {};
    check.report[file] = out;
    final MediaSource source = await loadExtractFixture(file);
    final bool fixture = isGeneratedExtractFixture(file);
    Future<void> step(String name, Future<void> Function() body) async {
      log?.call('$file: $name');
      final Stopwatch clock = Stopwatch()..start();
      try {
        await body();
        out['${name}Ms'] = clock.elapsedMilliseconds;
      } on MediaException catch (error) {
        out[name] = 'refused: ${error.message} (${error.detail})';
        if (!_mayRefuse(file, error)) {
          check.failures.add('$file $name: $error');
        }
      } on Object catch (error) {
        out[name] = 'failed: $error';
        check.failures.add('$file $name: $error');
      }
    }

    void expect(bool ok, String what) {
      if (!ok) check.failures.add('$file: $what');
    }

    await step('info', () async {
      final MediaInfo info = await extractor.info(source);
      out['info'] = info.toJson();
      expect(info.hasAudio && info.hasVideo, 'audio and video');
      if (fixture) {
        expect(
          (info.duration!.inMilliseconds - 10000).abs() < 100,
          'duration ${info.duration}',
        );
      }
    });

    await step('audio', () async {
      final Float32List whole = await samplesOf(extractor.audio(source));
      out['audioFrames'] = whole.length;
      // On the movie's timeline: the sound tracks' empty edits (76 ms and
      // 47 ms) before the sound, then what it decodes to.
      const Map<String, int> recordings = {
        'recorded_macos.mp4': 49145,
        'recorded_android.mp4': 64432,
      };
      final int? expected = recordings[file];
      if (expected != null) {
        expect(
          whole.length == expected,
          '${whole.length} frames, not $expected',
        );
        // The same sound everywhere: its level, to compare across platforms.
        out['rmsDbfs'] = toneOf(whole, 16000).rmsDbfs.toStringAsFixed(2);
      }
      if (fixture) {
        expect((whole.length - 160000).abs() < 1600, '${whole.length} frames');
        final tone = toneOf(
          Float32List.sublistView(whole, 16000, 144000),
          16000,
        );
        out['tone'] = {
          'frequency': tone.frequency.toStringAsFixed(1),
          'rmsDbfs': tone.rmsDbfs.toStringAsFixed(1),
        };
        expect((tone.frequency - 440).abs() < 2, 'tone ${tone.frequency} Hz');
        // Where the tone starts: the phase below sees a shift only modulo
        // one period of the tone, this sees whole periods.
        int onset = 0;
        while (onset < whole.length && whole[onset].abs() < 0.03) {
          onset++;
        }
        out['onsetMs'] = onset / 16;
      }
      // Three seconds from the middle, and the same as two neighbours.
      Future<Float32List> range(int fromMs, int ms) => samplesOf(
        extractor.audio(
          source,
          start: Duration(milliseconds: fromMs),
          duration: Duration(milliseconds: ms),
        ),
      );
      final int length = fixture ? 3000 : 1000;
      final Float32List middle = await range(1500, length);
      final Float32List a = await range(1500, length ~/ 4);
      final Float32List b = await range(
        1500 + length ~/ 4,
        length - length ~/ 4,
      );
      out['rangeFrames'] = middle.length;
      expect(middle.length == length * 16, 'range ${middle.length} frames');
      expect(
        a.length + b.length == middle.length,
        'neighbours ${a.length}+${b.length}',
      );
      double worst = 0;
      for (int i = 0; i < middle.length && i < a.length + b.length; i++) {
        final double v = i < a.length ? a[i] : b[i - a.length];
        worst = math.max(worst, (v - middle[i]).abs());
      }
      out['neighbourDifference'] = worst;
      expect(worst < 0.01, 'neighbours differ by $worst');
      if (fixture) {
        // The samples lie at the times they claim: the tone's phase.
        final double error = phaseErrorMs(
          middle,
          16000,
          const Duration(milliseconds: 1500),
        );
        out['phaseErrorMs'] = double.parse(error.toStringAsFixed(4));
        // ffmpeg places the WebM's and the MKV's a fraction of a
        // millisecond off, from their whole-millisecond times.
        expect(
          error.abs() < 0.1,
          'the range lies ${error.toStringAsFixed(3)} ms off',
        );
      }
    });

    await step('frames', () async {
      if (!fixture) {
        final MediaFrame frame = await extractor.frame(
          source,
          at: const Duration(seconds: 1),
          maxWidth: 320,
        );
        out['frame'] =
            '${frame.width}x${frame.height}, ${frame.bytes.length} bytes';
        expect(frame.width == 320, 'frame width ${frame.width}');
        return;
      }
      final Map<String, Object?> numbers = {};
      for (final (int ms, int wanted) in [
        (1000, 30),
        (3367, 101),
        (7500, 225),
      ]) {
        final MediaFrame frame = await extractor.frame(
          source,
          at: Duration(milliseconds: ms),
          format: MediaImageFormat.png,
        );
        final int? number = await frameNumber(frame.bytes);
        numbers['exact $ms'] = number;
        expect(number == wanted, 'exact frame at $ms ms: $number, not $wanted');
      }
      final MediaFrame key = await extractor.frame(
        source,
        at: const Duration(milliseconds: 3367),
        exact: false,
        format: MediaImageFormat.png,
      );
      final int? keyNumber = await frameNumber(key.bytes);
      numbers['key 3367'] = keyNumber;
      // A browser has no key-frame seek: it gives the frame asked for.
      expect(
        keyNumber != null &&
            (keyNumber % 60 == 0 || (kIsWeb && keyNumber == 101)),
        'key frame $keyNumber is not a key frame',
      );
      final List<MediaFrame> strip = await extractor.thumbnails(
        source,
        count: 5,
      );
      numbers['strip'] = [for (final f in strip) '${f.width}x${f.height}'];
      expect(strip.length == 5 && strip.every((f) => f.width == 160), 'strip');
      out['frames'] = numbers;
    });
  }
  check.report['failures'] = check.failures;
  return check;
}
