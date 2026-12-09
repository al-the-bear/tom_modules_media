/// Manually driven CI for tom_modules_media: every package and example
/// analysed and tested, strictly serially, and the demo application built.
///
/// The run itself — the flutter lock, the streamed, kept-in-full logs and
/// the one summary line — is `package:tom_build_base/ci.dart`'s. Started by
/// a person with `ci.sh`; nothing schedules it.
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:tom_build_base/ci.dart';
import 'package:tom_build_base/tom_build_base.dart';

/// This package's version, as its pubspec declares it.
const String mediaCiVersion = '0.1.0';

/// The stages, in the order `:all` runs them: the cheap, broad ones first,
/// the builds last.
const List<String> mediaCiStages = ['analyze', 'test', 'demo'];

const Map<String, String> mediaCiStageDescriptions = {
  'analyze':
      'pub get + analyze in every package, every example and the demo '
      'application',
  'test': 'every package suite that has one, strictly serial, one log each',
  'demo':
      "tom_media_demo built for release: the host's desktop platform and "
      'the web',
  'all': 'every stage above, in that order, continuing past a red',
};

/// The repository's packages, found rather than listed: every `tom_media_*`
/// directory with a `pubspec.yaml`, and its `example/` when it has one.
final class MediaCiWorkspace {
  MediaCiWorkspace(this.repoRoot);

  /// The repository is the parent of this package (`tom_media_build`).
  factory MediaCiWorkspace.find() {
    final Uri script = Platform.script;
    final String here = script.isScheme('file')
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
  }
}

/// The tool definition: one command per stage, plus `all`.
final ToolDefinition mediaCiTool = ciToolDefinition(
  name: 'tom_media_build',
  description:
      'Manually driven CI for tom_modules_media: analyze and test every '
      'package and example, and build the demo application, strictly '
      'serially, keeping every log. Started by a person (ci.sh); nothing '
      'schedules it.',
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
  ).run(resolveCiStages(requested, stages: mediaCiStages, inAll: (_) => true)),
);
