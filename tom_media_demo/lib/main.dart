/// Tom Media Demo: every tom_media module in one application, with the
/// checks the by-hand runs need and a device page whose text heads every
/// report.
///
/// The screens and checks are `tom_media_demo_kit`'s; this application
/// picks the implementations (`services.dart`, `platform/`) and arranges
/// the entries (`sections.dart`).
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_media_demo_kit/tom_media_demo_kit.dart';

import 'checks/catalogue.dart';
import 'checks/quit.dart';
import 'checks/unattended.dart';
import 'device.dart';
import 'platform/platform.dart' show pageArguments;
import 'sections.dart';
import 'services.dart';
import 'session.dart';
import 'session_store.dart';
import 'shell.dart';
import 'storage/storage_hub.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  DemoDevice device;
  try {
    device = await readDevice();
  } on Object {
    // The device plugin is no reason not to start: Dart's own facts do.
    device = DemoDevice.here(appName: 'Tom Media Demo');
  }
  final UnattendedRun? unattended;
  try {
    // A browser's page address carries the switches (`?run-checks=...`).
    unattended = UnattendedRun.parse([...args, ...pageArguments]);
  } on FormatException catch (e) {
    // ignore: avoid_print
    print('DEMO_USAGE ${e.message}');
    await quit(2);
  }
  if (unattended != null) {
    runApp(const _UnattendedApp());
    final UnattendedOutcome outcome = await unattended.run(
      DemoServices(
        DemoConfig.fromEnvironment(),
        storage: await StorageHub.open(device),
      ),
      device,
      // ignore: avoid_print
      out: print,
    );
    await quit(outcome.exitCode);
  }
  // The run of this device, as it was left: check results and notes.
  final DemoSession session = await DemoSession.open(
    device,
    store: await SessionStore.here(),
  );
  runApp(
    TomMediaDemoApp(
      session: session,
      services: DemoServices(
        DemoConfig.fromEnvironment(),
        storage: await StorageHub.open(device),
      ),
    ),
  );
}

class TomMediaDemoApp extends StatefulWidget {
  const TomMediaDemoApp({
    super.key,
    required this.session,
    required this.services,
  });

  final DemoSession session;
  final DemoServices services;

  @override
  State<TomMediaDemoApp> createState() => _TomMediaDemoAppState();
}

class _TomMediaDemoAppState extends State<TomMediaDemoApp> {
  final CheckOptions _options = CheckOptions();

  /// Where a storage call asks for a GitHub token.
  final GlobalKey<NavigatorState> _navigator = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    widget.services.storage.navigator = _navigator;
  }

  late final List<DemoSection> _sections = demoSections(
    widget.services,
    _options,
  );

  @override
  Widget build(BuildContext context) => MaterialApp(
    navigatorKey: _navigator,
    title: 'Tom Media Demo',
    theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
    home: DemoShell(sections: _sections, session: widget.session),
  );
}

/// What the window shows while the checks run unattended.
class _UnattendedApp extends StatelessWidget {
  const _UnattendedApp();

  @override
  Widget build(BuildContext context) => const MaterialApp(
    title: 'Tom Media Demo',
    home: Scaffold(
      body: Center(
        child: Text(
          'Running the automatic checks; the window closes when done.',
        ),
      ),
    ),
  );
}
