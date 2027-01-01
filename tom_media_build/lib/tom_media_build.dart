/// Manually driven CI for tom_modules_media: every package and example
/// analysed and tested, strictly serially, the demo application built, and
/// its release builds made and published.
///
/// The run itself — the flutter lock, the streamed, kept-in-full logs and
/// the one summary line — is `package:tom_build_base/ci.dart`'s. Started by
/// a person with `buildkit -p MEDBUILD :tool ci -- :all` (the `ci` program
/// of buildkit.yaml); nothing schedules it.
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:tom_build_base/ci.dart';
import 'package:tom_build_base/tom_build_base.dart';

/// This package's version, as its pubspec declares it.
const String mediaCiVersion = '0.1.0';

/// The stages: `:all` runs the first three, the cheap, broad ones first;
/// `:release` and `:publish` run only when named.
const List<String> mediaCiStages = [
  'analyze',
  'test',
  'demo',
  'release',
  'publish',
];

/// The stages `:all` leaves out: they sign, notarise and upload.
const Set<String> mediaCiReleaseStages = {'release', 'publish'};

/// Whether `:all` runs [stage].
bool mediaCiInAll(String stage) => !mediaCiReleaseStages.contains(stage);

/// The GitHub repository whose releases carry the demo's builds.
const String mediaReleaseRepository = 'al-the-bear/tom_modules_media';

const Map<String, String> mediaCiStageDescriptions = {
  'analyze':
      'pub get + analyze in every package, every example and the demo '
      'application',
  'test': 'every package suite that has one, strictly serial, one log each',
  'demo':
      "tom_media_demo built for release: the host's desktop platform and "
      'the web',
  'release':
      "tom_media_demo's release builds this host makes, into "
      'tom_media_build/release/<version>/: on macOS the signed and '
      'notarised macOS zip, the Android APK and the signed iOS build (not '
      'kept: an iPhone installs it from this Mac); on Windows the Windows '
      'zip; on Linux the Linux tarball',
  'publish':
      'every file in tom_media_build/release/<version>/ uploaded to the '
      'GitHub release tom_media_demo-v<version> of '
      '$mediaReleaseRepository (made when missing), with gh',
  'all':
      'analyze, test and demo, in that order, continuing past a red '
      '(not release or publish)',
};

/// The demo's files of one release, named by version and platform.
enum DemoArtifact {
  macos('macos.zip'),
  android('android.apk'),
  windows('windows-x64.zip'),
  linux('linux-x64.tar.gz');

  const DemoArtifact(this.suffix);
  final String suffix;

  String fileName(String version) => 'tom_media_demo-$version-$suffix';
}

/// The version a release of the demo carries: its pubspec's version
/// without the build number (`0.1.0+1` is `0.1.0`).
String demoReleaseVersion(String pubspec) {
  final RegExpMatch? m = RegExp(
    r'^version:\s*([^\s+]+)',
    multiLine: true,
  ).firstMatch(pubspec);
  if (m == null) throw const FormatException('the pubspec has no version');
  return m.group(1)!;
}

/// The GitHub release tag of [version].
String demoReleaseTag(String version) => 'tom_media_demo-v$version';

/// The repository's packages, found rather than listed: every `tom_media_*`
/// directory with a `pubspec.yaml`, and its `example/` when it has one.
final class MediaCiWorkspace {
  MediaCiWorkspace(this.repoRoot);

  /// The repository is the parent of this package (`tom_media_build`): found
  /// from the running script under `dart run`, else from the current
  /// directory, the package's own when buildkit runs the compiled program
  /// (`buildkit -p MEDBUILD :tool ci`), whose script lies in buildkit's tool
  /// cache.
  factory MediaCiWorkspace.find() {
    final Uri script = Platform.script;
    final String here = script.isScheme('file') && script.path.endsWith('.dart')
        ? File.fromUri(script).parent.parent.path
        : Directory.current.path;
    return MediaCiWorkspace(p.dirname(p.absolute(here)));
  }

  final String repoRoot;

  /// Every package and example, sorted by name.
  List<CiPackage> packages() {
    final List<CiPackage> found = [];
    for (final FileSystemEntity e in Directory(repoRoot).listSync()) {
      if (e is! Directory) continue;
      final String base = p.basename(e.path);
      if (!base.startsWith('tom_media_')) continue;
      if (!File(p.join(e.path, 'pubspec.yaml')).existsSync()) continue;
      found.add(_package(base, e.path));
      final String example = p.join(e.path, 'example');
      if (File(p.join(example, 'pubspec.yaml')).existsSync()) {
        found.add(_package('$base/example', example));
      }
    }
    found.sort((a, b) => a.name.compareTo(b.name));
    return found;
  }

  CiPackage package(String name) => _package(name, p.join(repoRoot, name));

  /// The demo's release version, from its pubspec.
  String demoVersion() => demoReleaseVersion(
    File(p.join(repoRoot, 'tom_media_demo', 'pubspec.yaml')).readAsStringSync(),
  );

  /// Where the release builds of [version] are put (gitignored).
  String releaseDir(String version) =>
      p.join(repoRoot, 'tom_media_build', 'release', version);

  CiPackage _package(String name, String dir) =>
      CiPackage(name: name, directory: dir, isFlutter: ciIsFlutterPackage(dir));

  /// Why [pkg] has no suite, or null when it has one.
  static String? noSuiteReason(CiPackage pkg) {
    final Directory test = Directory(p.join(pkg.directory, 'test'));
    if (!test.existsSync()) return 'no test/ directory';
    final bool any = test
        .listSync(recursive: true)
        .any((e) => e is File && e.path.endsWith('_test.dart'));
    return any ? null : 'no *_test.dart under test/';
  }
}

/// The run of the stages over [workspace].
CiRun mediaCiRun({
  required MediaCiWorkspace workspace,
  required StringSink console,
}) => CiRun(
  toolName: 'tom_media_build',
  repositoryRoot: workspace.repoRoot,
  lockPath: ciFlutterLockPath(
    repositoryRoot: workspace.repoRoot,
    workspaceRoot: p.dirname(p.dirname(workspace.repoRoot)),
  ),
  logRoot: p.join(workspace.repoRoot, 'tom_media_build', 'testlog'),
  stageDescriptions: mediaCiStageDescriptions,
  console: console,
  runStage: (CiRun run, String stage) => _stage(workspace, run, stage),
);

Future<void> _stage(MediaCiWorkspace ws, CiRun run, String stage) async {
  switch (stage) {
    case 'analyze':
      for (final CiPackage pkg in ws.packages()) {
        await run.step(stage, pkg.name, 'analyze.${pkg.logName}.log', [
          run.tool(pkg, ['pub', 'get']),
          run.tool(pkg, ['analyze']),
        ], needsFlutter: pkg.isFlutter);
      }
    case 'test':
      for (final CiPackage pkg in ws.packages()) {
        final String? none = MediaCiWorkspace.noSuiteReason(pkg);
        if (none != null) continue;
        await run.step(
          stage,
          pkg.name,
          '${pkg.logName}.log',
          [
            run.tool(pkg, ['test']),
          ],
          needsFlutter: pkg.isFlutter,
          counts: true,
        );
      }
    case 'demo':
      final CiPackage demo = ws.package('tom_media_demo');
      final String host = Platform.operatingSystem;
      if (const {'macos', 'linux', 'windows'}.contains(host)) {
        await run.step(stage, 'tom_media_demo $host', 'demo.$host.log', [
          run.tool(demo, ['build', host, '--release']),
        ], needsFlutter: true);
      }
      await run.step(stage, 'tom_media_demo web', 'demo.web.log', [
        run.tool(demo, ['build', 'web', '--release']),
      ], needsFlutter: true);
    case 'release':
      await _release(ws, run, stage);
    case 'publish':
      await _publish(ws, run, stage);
  }
}

/// Who signs the macOS release: the identity `MEDIA_MACOS_SIGNING_IDENTITY`
/// names, else the Developer ID Application identity of the team
/// `MEDIA_TEAM_ID` (default the team's, 76GL2352WM) in the keychain.
List<String> _macosSigner() {
  final Map<String, String> env = Platform.environment;
  final String? identity = env['MEDIA_MACOS_SIGNING_IDENTITY'];
  if (identity != null && identity.isNotEmpty) {
    return ['--identity', identity];
  }
  final String? team = env['MEDIA_TEAM_ID'];
  return ['--team', team != null && team.isNotEmpty ? team : '76GL2352WM'];
}

Future<void> _release(MediaCiWorkspace ws, CiRun run, String stage) async {
  final CiPackage demo = ws.package('tom_media_demo');
  final String version = ws.demoVersion();
  final String out = ws.releaseDir(version);
  Directory(out).createSync(recursive: true);
  String fresh(DemoArtifact a) {
    final String path = p.join(out, a.fileName(version));
    final File f = File(path);
    if (f.existsSync()) f.deleteSync();
    return path;
  }

  String built(String relative) =>
      p.joinAll([demo.directory, ...relative.split('/')]);
  switch (Platform.operatingSystem) {
    case 'macos':
      final String zip = fresh(DemoArtifact.macos);
      await run.step(
        stage,
        'macos',
        'release.macos.log',
        [
          run.tool(demo, ['build', 'macos', '--release']),
          // Signed inside out with the team's Developer ID Application
          // identity (ad hoc without one), notarised, stapled and zipped:
          // the demo's `package: macos:` (its buildkit.yaml).
          CiCommand('buildkit', [
            '-p',
            'MEDDEMO',
            ':package',
            '--only',
            'macos',
            '--sign',
            ..._macosSigner(),
            '--output',
            zip,
          ], workingDirectory: demo.directory),
        ],
        needsFlutter: true,
        produces: zip,
      );
      final String apk = fresh(DemoArtifact.android);
      await run.step(
        stage,
        'android',
        'release.android.log',
        [
          run.tool(demo, ['build', 'apk', '--release']),
          CiCommand('cp', [
            built('build/app/outputs/flutter-apk/app-release.apk'),
            apk,
          ], workingDirectory: demo.directory),
        ],
        needsFlutter: true,
        produces: apk,
      );
      // Signed for the team's registered devices; installed from this Mac
      // (README), so it is checked to build and not kept.
      await run.step(
        stage,
        'ios',
        'release.ios.log',
        [
          run.tool(demo, ['build', 'ios', '--release']),
        ],
        needsFlutter: true,
        produces: built('build/ios/iphoneos/Runner.app/Info.plist'),
      );
    case 'windows':
      final String zip = fresh(DemoArtifact.windows);
      final String staged = p.join(out, 'tom_media_demo');
      final String release = built('build/windows/x64/runner/Release');
      await run.step(
        stage,
        'windows',
        'release.windows.log',
        [
          run.tool(demo, ['build', 'windows', '--release']),
          CiCommand('powershell', [
            '-NoProfile',
            '-Command',
            "\$s = '$staged'; "
                'Remove-Item -Recurse -Force \$s -ErrorAction SilentlyContinue; '
                "Copy-Item -Recurse '$release' \$s; "
                "Compress-Archive -Path \$s -DestinationPath '$zip' -Force; "
                'Remove-Item -Recurse -Force \$s',
          ], workingDirectory: demo.directory),
        ],
        needsFlutter: true,
        produces: zip,
      );
    case 'linux':
      final String tar = fresh(DemoArtifact.linux);
      await run.step(
        stage,
        'linux',
        'release.linux.log',
        [
          run.tool(demo, ['build', 'linux', '--release']),
          CiCommand('tar', [
            '-czf',
            tar,
            '-C',
            built('build/linux/x64/release'),
            '--transform',
            's,^bundle,tom_media_demo,',
            'bundle',
          ], workingDirectory: demo.directory),
        ],
        needsFlutter: true,
        produces: tar,
      );
    default:
      run.skip(
        stage,
        stage,
        'release.log',
        'no release build on ${Platform.operatingSystem}',
      );
  }
}

Future<void> _publish(MediaCiWorkspace ws, CiRun run, String stage) async {
  final String version = ws.demoVersion();
  final Directory dir = Directory(ws.releaseDir(version));
  final List<String> files = dir.existsSync()
      ? [
          for (final FileSystemEntity e in dir.listSync())
            if (e is File) e.path,
        ]
      : [];
  files.sort();
  if (files.isEmpty) {
    run.fail(
      stage,
      stage,
      'publish.log',
      'nothing in ${dir.path}: run :release first, or copy the other hosts\' '
          'builds there',
    );
    return;
  }
  final String tag = demoReleaseTag(version);
  final bool exists =
      Process.runSync('gh', [
        'release',
        'view',
        tag,
        '--repo',
        mediaReleaseRepository,
      ], runInShell: Platform.isWindows).exitCode ==
      0;
  await run.step(stage, tag, 'publish.log', [
    if (!exists)
      CiCommand('gh', [
        'release',
        'create',
        tag,
        '--repo',
        mediaReleaseRepository,
        '--title',
        'Tom Media Demo $version',
        '--notes',
        'The Tom Media Demo application, version $version, for the '
            'by-hand runs. How to install each file: '
            'https://github.com/$mediaReleaseRepository/blob/main/'
            'tom_media_demo/README.md#installing. iOS is installed from a '
            'Mac (the same README).',
      ], workingDirectory: dir.path),
    CiCommand('gh', [
      'release',
      'upload',
      tag,
      ...files,
      '--clobber',
      '--repo',
      mediaReleaseRepository,
    ], workingDirectory: dir.path),
  ]);
}

/// The tool definition: one command per stage, plus `all`.
final ToolDefinition mediaCiTool = ciToolDefinition(
  name: 'tom_media_build',
  description:
      'Manually driven CI for tom_modules_media: analyze and test every '
      'package and example, and build the demo application, strictly '
      'serially, keeping every log. Started by a person (buildkit -p '
      'MEDBUILD :tool ci -- <stages>); nothing schedules it.',
  examplePrefix: 'buildkit -p MEDBUILD :tool ci --',
  version: mediaCiVersion,
  stages: mediaCiStages,
  descriptions: mediaCiStageDescriptions,
  helpFooter:
      'Logs: tom_media_build/testlog/<timestamp>/ — one per package and '
      'step. The last line of output is the summary.',
);

/// The runner: the stages named run in the order given, past any red.
ToolRunner mediaCiRunner({StringSink? console}) => ciToolRunner(
  tool: mediaCiTool,
  console: console,
  runStages: (List<String> requested, StringSink out) => mediaCiRun(
    workspace: MediaCiWorkspace.find(),
    console: out,
  ).run(resolveCiStages(requested, stages: mediaCiStages, inAll: mediaCiInAll)),
);
