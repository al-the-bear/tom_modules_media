// Measures the music analyzer on a set of real music named by a manifest,
// where the music lies: nothing of it is copied, and no file of it may
// become a fixture.
//
//   dart run tool/measure_music.dart [--manifest <tsv>] [--out <tsv>]
//       [--jobs <n>] [--only <category,...>] [--preferred <bpm>]
//
// The manifest (default ~/Music/tom_tempo_key/manifest.tsv) has one line per
// item, tab-separated: category, the tempo label (empty: no tempo
// expected), the key label (empty: no key expected or none named; `C/F`:
// either; a `bass` row is scored on its tonic), 1 for a loop (repeated to
// 30 s, as it is made to be played) or 0, and the files, `|`-separated, mixed
// when several. Lines starting with `#` are comments. White noise, two tones
// and silence are added as `synthetic`. Every file is decoded by `ffmpeg` to
// 22.05 kHz mono.
//
// It prints the tallies per category and writes one line per item to
// --out. [measureMusic] does the same for any analyzer, for trying variants.
import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:tom_media_analysis_dart/tom_media_analysis_dart.dart';

/// The rate every item is decoded at.
const int measureRate = 22050;

/// One line of the manifest.
final class MusicItem {
  MusicItem(this.category, this.bpm, this.keys, this.loop, this.files);

  /// Reads a manifest line; null for a comment or an empty line.
  static MusicItem? parse(String line) {
    if (line.trim().isEmpty || line.startsWith('#')) return null;
    final List<String> f = line.split('\t');
    if (f.length < 5) throw FormatException('5 columns expected', line);
    return MusicItem(
      f[0],
      f[1].isEmpty ? null : double.parse(f[1]),
      [
        for (final String k in f[2].split('/'))
          if (k.isNotEmpty) k,
      ],
      f[3] == '1',
      f[4].split('|'),
    );
  }

  final String category;
  final double? bpm;

  /// The keys counted right (one, or either of two).
  final List<String> keys;
  final bool loop;
  final List<String> files;

  /// A short name for the report.
  String get name => files.length == 1
      ? files.single.split('/').last
      : 'mix of ${files.length}: ${files.first.split('/').last}';
}

/// What an analyzer made of one item.
final class MusicVerdict {
  MusicVerdict(this.item, this.result);

  final MusicItem item;
  final MusicAnalysis result;

  /// `ok`, `octave` (the half or double), `4/3` (four thirds or three
  /// quarters), `third` (three times or a third), `other`, `none`; for an
  /// item without a tempo `noneOk` or `answered`.
  String get tempo {
    final MusicTempo? t = result.tempo;
    final double? want = item.bpm;
    if (want == null) return t == null ? 'noneOk' : 'answered';
    if (t == null) return 'none';
    final double r = t.bpm / want;
    bool near(double x) => (r / x - 1).abs() <= 0.04;
    if (near(1)) return 'ok';
    if (near(2) || near(0.5)) return 'octave';
    if (near(4 / 3) || near(3 / 4)) return '4/3';
    if (near(3) || near(1 / 3) || near(1.5) || near(2 / 3)) return 'third';
    return 'other';
  }

  /// Whether either tempo candidate is right.
  bool get tempoEither {
    final MusicTempo? t = result.tempo;
    final double? want = item.bpm;
    if (t == null || want == null) return false;
    return (t.bpm / want - 1).abs() <= 0.04 ||
        (t.alternative / want - 1).abs() <= 0.04;
  }

  /// `ok`, `second` (the second choice is right), a near key (`fifth`,
  /// `relative`, `parallel`, `flat7` — the key a whole step below), `other`,
  /// `none`; for an item without a key `noneOk` or `answered`.
  String get key {
    final MusicKeyEstimate? k = result.key;
    if (item.keys.isEmpty) return k == null ? 'noneOk' : 'answered';
    if (k == null) return 'none';
    final List<MusicKey> want = [for (final s in item.keys) MusicKey.parse(s)];
    final bool tonicOnly = item.category == 'bass';
    bool same(MusicKey a, MusicKey b) =>
        a.tonic == b.tonic && (tonicOnly || a.mode == b.mode);
    if (want.any((w) => same(k.key, w))) return 'ok';
    if (want.any((w) => same(k.alternative, w))) return 'second';
    final MusicKey w = want.first;
    final MusicKey g = k.key;
    final int d = (g.tonic - w.tonic + 12) % 12;
    if (g.mode == w.mode && (d == 7 || d == 5)) return 'fifth';
    if (g == w.relative) return 'relative';
    if (g.tonic == w.tonic) return 'parallel';
    if (d == 10) return 'flat7';
    return 'other';
  }

  String toTsv() {
    final MusicTempo? t = result.tempo;
    final MusicKeyEstimate? k = result.key;
    return [
      item.category,
      item.name,
      item.bpm?.toStringAsFixed(0) ?? '',
      t == null
          ? '-'
          : '${t.bpm.toStringAsFixed(1)} ${t.alternative.toStringAsFixed(1)} '
                '${t.confidence.toStringAsFixed(2)}',
      tempo,
      item.keys.join('/'),
      k == null
          ? '-'
          : '${k.key.name} ${k.alternative.name} '
                '${k.confidence?.toStringAsFixed(2) ?? '-'}',
      key,
    ].join('\t');
  }
}

/// Decodes [path] to mono float samples at [measureRate] with ffmpeg.
Future<Float32List> decodeFile(String path) async {
  final ProcessResult r = await Process.run('ffmpeg', [
    '-v', 'error', '-i', path, '-ac', '1', '-ar', '$measureRate', //
    '-f', 'f32le', '-',
  ], stdoutEncoding: null);
  if (r.exitCode != 0) throw StateError('ffmpeg failed on $path: ${r.stderr}');
  final Uint8List b = Uint8List.fromList(r.stdout as List<int>);
  return Float32List.view(b.buffer, 0, b.length ~/ 4);
}

/// The sound of [item]: each file decoded, a loop repeated to 30 s, the
/// files mixed and the mix brought to a peak of 0.8.
Future<Float32List> itemSound(MusicItem item) async {
  final List<Float32List> parts = [
    for (final String f in item.files) await decodeFile(f),
  ];
  final int n = item.loop
      ? 30 * measureRate
      : parts.map((p) => p.length).reduce(math.max);
  final Float32List out = Float32List(n);
  for (final Float32List p in parts) {
    if (p.isEmpty) continue;
    for (int i = 0; i < n; i++) {
      if (item.loop) {
        out[i] += p[i % p.length];
      } else if (i < p.length) {
        out[i] += p[i];
      }
    }
  }
  double peak = 0;
  for (final double v in out) {
    peak = math.max(peak, v.abs());
  }
  if (peak > 0) {
    for (int i = 0; i < n; i++) {
      out[i] = out[i] / peak * 0.8;
    }
  }
  return out;
}

/// White noise, a 1 kHz and a 220 Hz tone, and silence, 20 s each.
List<(String, Float32List)> syntheticNone() {
  final math.Random rnd = math.Random(3);
  const int n = 20 * measureRate;
  return [
    (
      'white noise',
      Float32List.fromList([
        for (int i = 0; i < n; i++) (rnd.nextDouble() * 2 - 1) * 0.3,
      ]),
    ),
    for (final double hz in [1000, 220])
      (
        'tone ${hz.round()} Hz',
        Float32List.fromList([
          for (int i = 0; i < n; i++)
            0.3 * math.sin(2 * math.pi * hz * i / measureRate),
        ]),
      ),
    ('silence', Float32List(n)),
  ];
}

MusicAnalysis _run(MediaMusicAnalyzer analyzer, Float32List s) {
  const PcmFormat format = PcmFormat(sampleRate: measureRate);
  for (int at = 0; at < s.length; at += 4096) {
    analyzer.add(
      AudioChunk(
        format: format,
        samples: Float32List.sublistView(s, at, math.min(s.length, at + 4096)),
      ),
    );
  }
  return analyzer.finish();
}

/// Measures [make]'s analyzers on every item of [items] (plus the synthetic
/// "none" items), [jobs] at a time, each in an isolate of its own.
Future<List<MusicVerdict>> measureMusic(
  List<MusicItem> items,
  MediaMusicAnalyzer Function() make, {
  int jobs = 6,
  void Function(int done, int total)? onProgress,
}) async {
  final List<(MusicItem, Future<Float32List> Function())> work = [
    for (final MusicItem i in items) (i, () => itemSound(i)),
    for (final (String name, Float32List s) in syntheticNone())
      (MusicItem('synthetic', null, const [], false, [name]), () async => s),
  ];
  final List<MusicVerdict?> out = List.filled(work.length, null);
  int next = 0, done = 0;
  Future<void> worker() async {
    while (next < work.length) {
      final int at = next++;
      final (MusicItem item, Future<Float32List> Function() sound) = work[at];
      final Float32List s = await sound();
      final MusicAnalysis r = await Isolate.run(() => _run(make(), s));
      out[at] = MusicVerdict(item, r);
      onProgress?.call(++done, work.length);
    }
  }

  await Future.wait([for (int i = 0; i < jobs; i++) worker()]);
  return out.cast<MusicVerdict>();
}

/// The tallies per category, as printed.
String summarize(List<MusicVerdict> verdicts) {
  final Map<String, List<MusicVerdict>> by = {};
  for (final MusicVerdict v in verdicts) {
    (by[v.item.category] ??= []).add(v);
  }
  String count(Iterable<String> xs) {
    final Map<String, int> c = {};
    for (final String x in xs) {
      c[x] = (c[x] ?? 0) + 1;
    }
    final List<String> keys = c.keys.toList()..sort();
    return keys.map((k) => '$k ${c[k]}').join(', ');
  }

  final StringBuffer b = StringBuffer();
  for (final MapEntry<String, List<MusicVerdict>> e in by.entries) {
    final List<MusicVerdict> vs = e.value;
    final int either = vs.where((v) => v.tempoEither).length;
    b.writeln('${e.key} (${vs.length})');
    b.writeln(
      '  tempo: ${count(vs.map((v) => v.tempo))}'
      '${vs.first.item.bpm == null ? '' : '; either candidate $either'}',
    );
    b.writeln('  key:   ${count(vs.map((v) => v.key))}');
    final String? split = keyConfidenceSplit(vs);
    if (split != null) b.writeln('  key confidence: $split');
  }
  final List<MusicVerdict> music = [
    for (final MusicVerdict v in verdicts)
      if (v.item.bpm != null) v,
  ];
  final int ok = music.where((v) => v.tempo == 'ok').length;
  final int oct = music.where((v) => v.tempo == 'octave').length;
  b.writeln(
    'tempo, all music (${music.length}): right $ok, '
    'right or the half or double ${ok + oct}, '
    'either candidate ${music.where((v) => v.tempoEither).length}',
  );
  return b.toString();
}

/// How the key confidence separates right first answers from wrong ones
/// among [verdicts] (items with a key and an answer): the medians of each,
/// and how many answers at or above 0.45 are right against those below.
/// Null when there is nothing to compare.
String? keyConfidenceSplit(List<MusicVerdict> verdicts) {
  final List<(double, bool)> rows = [
    for (final MusicVerdict v in verdicts)
      if (v.item.keys.isNotEmpty && v.result.key?.confidence != null)
        (v.result.key!.confidence!, v.key == 'ok'),
  ];
  if (rows.isEmpty) return null;
  double median(Iterable<double> xs) {
    final List<double> s = xs.toList()..sort();
    return s.isEmpty ? double.nan : s[s.length ~/ 2];
  }

  String share(Iterable<(double, bool)> xs) {
    final List<(double, bool)> l = xs.toList();
    return '${l.where((r) => r.$2).length} of ${l.length} right';
  }

  return 'median ${median(rows.where((r) => r.$2).map((r) => r.$1)).toStringAsFixed(2)} '
      'right, ${median(rows.where((r) => !r.$2).map((r) => r.$1)).toStringAsFixed(2)} '
      'wrong; at 0.45 or more ${share(rows.where((r) => r.$1 >= 0.45))}, '
      'below ${share(rows.where((r) => r.$1 < 0.45))}';
}

DartMusicAnalyzer Function() _dart(double preferred) =>
    () => DartMusicAnalyzer(preferredBpm: preferred);

Future<void> main(List<String> args) async {
  String? opt(String name) {
    final int i = args.indexOf('--$name');
    return i >= 0 && i + 1 < args.length ? args[i + 1] : null;
  }

  final String home = Platform.environment['HOME'] ?? '';
  final String manifest =
      opt('manifest') ?? '$home/Music/tom_tempo_key/manifest.tsv';
  final Set<String>? only = opt('only')?.split(',').toSet();
  final List<MusicItem> items = [
    for (final String line in File(manifest).readAsLinesSync())
      ?MusicItem.parse(line),
  ].where((i) => only == null || only.contains(i.category)).toList();
  final List<MusicVerdict> verdicts = await measureMusic(
    items,
    _dart(double.parse(opt('preferred') ?? '110')),
    jobs: int.parse(opt('jobs') ?? '6'),
    onProgress: (d, t) {
      if (d % 50 == 0 || d == t) stderr.writeln('$d of $t');
    },
  );
  final String? out = opt('out');
  if (out != null) {
    File(
      out,
    ).writeAsStringSync('${verdicts.map((v) => v.toTsv()).join('\n')}\n');
  }
  stdout.write(summarize(verdicts));
}
