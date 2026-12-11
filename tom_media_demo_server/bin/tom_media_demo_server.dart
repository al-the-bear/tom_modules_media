// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The server: `tom_media_demo_server [config=<file>] [port=<n>] ...`.
///
/// `tom_media_demo_server health [config=<file>] ...` is the container's
/// health check instead: it asks the running server's `/health` (on the
/// configured host and port) and exits 0 when it answers 200, else 1.
///
/// The configuration file (`config=`, `MEDIA_DEMO_CONFIG`, or `server.yaml`
/// in the working directory) holds `tom_core_server`'s keys and the
/// server's own under `mediaDemo:`; the environment and `key=value`
/// arguments override it.
///
/// This file is the reflection root (`buildkit.yaml`): regenerate
/// `tom_media_demo_server.reflection.dart` with `buildkit :reflectiongenerator`
/// after changing a reflected type.
library;

import 'dart:io';

import 'package:tom_core_server/tom_core_server.dart';
import 'package:tom_media_demo_server/tom_media_demo_server.dart';

import 'tom_media_demo_server.reflection.dart';

Future<void> main(List<String> args) async {
  final bool health = args.isNotEmpty && args.first == 'health';
  if (health) args = args.sublist(1);
  initializeReflection();
  mediaDemoInitialize(configFile: mediaDemoConfigFile(args));
  final MediaDemoServerConfiguration configuration =
      MediaDemoServerConfiguration(args);
  if (health) {
    exit(
      await mediaDemoHealthCheck(
        mediaDemoHealthUrl(configuration),
        err: stderr,
      ),
    );
  }
  tomLog.setLogLevelByName(configuration.logLevel);
  await MediaDemoServerApp.start(configuration);
}
