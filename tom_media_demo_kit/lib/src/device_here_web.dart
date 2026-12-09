import 'package:web/web.dart' as web;

import 'device.dart';

DemoDevice deviceHere({String? appName, String? appVersion}) => DemoDevice(
  platform: 'Web',
  osVersion: web.window.navigator.userAgent,
  processors: web.window.navigator.hardwareConcurrency,
  appName: appName,
  appVersion: appVersion,
);
