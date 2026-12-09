/// Tom Media Demo: every tom_media module in one application, with the
/// checks the by-hand runs need and a device page whose text heads every
/// report.
///
/// The screens and checks are `tom_media_demo_kit`'s; this application
/// picks the implementations (`services.dart`, `platform/`) and arranges
/// the entries (`sections.dart`).
library;

import 'package:flutter/material.dart';
import 'package:tom_media_demo_kit/tom_media_demo_kit.dart';

import 'checks/catalogue.dart';
import 'device.dart';
import 'sections.dart';
import 'services.dart';
import 'session.dart';
import 'session_store.dart';
import 'shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  DemoDevice device;
  try {
    device = await readDevice();
  } on Object {
    // The device plugin is no reason not to start: Dart's own facts do.
    device = DemoDevice.here(appName: 'Tom Media Demo');
  }
  // The run of this device, as it was left: check results and notes.
  final DemoSession session = await DemoSession.open(
    device,
    store: await SessionStore.here(),
  );
  runApp(
    TomMediaDemoApp(
      session: session,
      services: DemoServices(DemoConfig.fromEnvironment()),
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
  late final List<DemoSection> _sections = demoSections(
    widget.services,
    _options,
  );

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Tom Media Demo',
    theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
    home: DemoShell(sections: _sections, session: widget.session),
  );
}
