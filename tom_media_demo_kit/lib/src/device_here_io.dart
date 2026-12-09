import 'dart:io' show Platform;

import 'device.dart';

DemoDevice deviceHere({String? appName, String? appVersion}) => DemoDevice(
  platform: switch (Platform.operatingSystem) {
    'macos' => 'macOS',
    'ios' => 'iOS',
    'android' => 'Android',
    'windows' => 'Windows',
    'linux' => 'Linux',
    final String other => other,
  },
  osVersion: Platform.operatingSystemVersion,
  processors: Platform.numberOfProcessors,
  appName: appName,
  appVersion: appVersion,
);
