// Writes the two stereo analysis fixtures and their loudness references; a
// D4rt step script of this package's pipelines (buildkit.yaml `pipelines:`):
//
//   buildkit -p MEDKIT :pipeline stereo-fixtures
//
// The other fixtures of assets/analysis/ are the media probe's (retired;
// archived in `tom_archived`, `code/261207_tom-media-probe/tom_modules/
// tom_media_probe/assets`), mono, with references FFmpeg measured on their
// mono mix. EBU R128 measures each channel of a stereo file before summing
// them, so the analyzer is held to stereo references as well:
//
// - `stereo_tone.flac`: EBU Tech 3341 case 1, a 1 kHz sine at -23 dBFS in both
//   channels for 20 s, which reads -23.0 LUFS.
// - `stereo_split.flac`: 30 s of `en_two` (speech) in the left channel and
//   `m120_c_major` (music, repeated) 6 dB lower in the right. Its mono mix
//   (the mean of the channels) averages two unrelated signals and reads 6 LU
//   lower (-30.4 against -24.3 LUFS): a meter that mixes down first misses
//   the reference by far.
//
// Each reference is what FFmpeg's `ebur128` filter measures for the file at
// 48 kHz with both channels. Needs ffmpeg on the PATH.
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:tom_aibuild_base/scripting.dart';

Future<void> step(StepContext c) async {
  final folder = p.join(c.folder, 'assets', 'analysis');

  final tone = p.join(folder, 'stereo_tone.flac');
  await ffmpeg([
    '-f',
    'lavfi',
    '-i',
    'sine=frequency=1000:sample_rate=48000:duration=20',
    '-af',
    // lavfi's sine is at 1/8 of full scale: lift it to full first.
    'volume=-23dB:precision=double,'
        'volume=18.0618dB:precision=double,pan=stereo|c0=c0|c1=c0',
    '-c:a',
    'flac',
    tone,
  ]);
  await reference(
    c,
    folder,
    'stereo_tone',
    'EBU Tech 3341 case 1: 1 kHz sine at -23 dBFS in both channels, '
        'generated',
    20.0,
  );

  final split = p.join(folder, 'stereo_split.flac');
  await ffmpeg([
    '-i',
    p.join(folder, 'en_two.flac'),
    '-stream_loop',
    '-1',
    '-i',
    p.join(folder, 'm120_c_major.flac'),
    '-filter_complex',
    '[0:a]aresample=48000,atrim=0:30,asetpts=N/SR/TB[l];'
        '[1:a]aresample=48000,atrim=0:30,asetpts=N/SR/TB,volume=-6dB[r];'
        '[l][r]join=inputs=2:channel_layout=stereo[out]',
    '-map',
    '[out]',
    '-c:a',
    'flac',
    split,
  ]);
  await reference(
    c,
    folder,
    'stereo_split',
    'en_two (FLEURS, CC-BY-4.0) in the left channel, m120_c_major '
        '(generated) 6 dB lower in the right, 30 s',
    30.0,
  );
}

/// Runs ffmpeg quietly, overwriting its output; throws when it fails.
Future<void> ffmpeg(List<String> args) async {
  final result = await Process.run('ffmpeg', [
    '-hide_banner',
    '-loglevel',
    'error',
    '-y',
    ...args,
  ]);
  if (result.exitCode != 0) {
    throw 'ffmpeg failed (exit ${result.exitCode}): ${result.stderr}';
  }
}

/// Writes `<name>.json` beside `<name>.flac`: its source, length and what
/// FFmpeg's EBU R128 meter measures for it in stereo at 48 kHz.
Future<void> reference(
  StepContext c,
  String folder,
  String name,
  String source,
  double seconds,
) async {
  final loudness = await ebur128(p.join(folder, '$name.flac'));
  final json = const JsonEncoder.withIndent('  ').convert({
    'source': source,
    'seconds': seconds,
    'loudness': loudness,
  });
  c.write(p.join(folder, '$name.json'), '$json\n');
  c.log('wrote $name.flac and $name.json');
}

/// FFmpeg's EBU R128 meter over the file in stereo at 48 kHz.
Future<Map<String, Object?>> ebur128(String path) async {
  final result = await Process.run('ffmpeg', [
    '-hide_banner',
    '-nostats',
    '-i',
    path,
    '-ar',
    '48000',
    '-af',
    'ebur128=peak=sample',
    '-f',
    'null',
    '-',
  ]);
  final out = result.stderr as String;
  final shorts = <double>[];
  for (final m in RegExp(r' S:\s*(-?[\d.]+)').allMatches(out)) {
    final value = double.parse(m.group(1)!);
    if (value > -70) shorts.add(value);
  }
  final summary = out.substring(out.lastIndexOf('Summary:'));
  double value(String name) => double.parse(
    RegExp('$name' r':\s*(-?[\d.]+)').firstMatch(summary)!.group(1)!,
  );
  double? shortTermMax;
  for (final s in shorts) {
    if (shortTermMax == null || s > shortTermMax) shortTermMax = s;
  }
  return {
    'integratedLufs': value(r'\bI'),
    'rangeLu': value('LRA'),
    'shortTermMaxLufs': shortTermMax,
    'samplePeakDbfs': value('Peak'),
    'meter': 'FFmpeg ebur128, stereo, 48 kHz',
  };
}
