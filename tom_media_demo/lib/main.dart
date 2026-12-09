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

import 'device.dart';
import 'sections.dart';
import 'services.dart';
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
  runApp(
    TomMediaDemoApp(
      session: DemoSession(device),
      services: DemoServices(DemoConfig.fromEnvironment()),
    ),
  );
}

class TomMediaDemoApp extends StatelessWidget {
  const TomMediaDemoApp({
    super.key,
    required this.session,
    required this.services,
  });

  final DemoSession session;
  final DemoServices services;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Tom Media Demo',
    theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
    home: DemoShell(sections: demoSections(services), session: session),
  );
}
