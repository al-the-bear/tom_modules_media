import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:tom_media_demo_kit/tom_media_demo_kit.dart';

import 'device_memory.dart';

/// The device the demo runs on, as fully as the platform tells it: the
/// model, the operating system's version, the processors and the memory,
/// and the demo's own version. Its text heads every report.
Future<DemoDevice> readDevice() async {
  final PackageInfo app = await PackageInfo.fromPlatform();
  final String version = '${app.version}+${app.buildNumber}';
  final DemoDevice here = DemoDevice.here(
    appName: 'Tom Media Demo',
    appVersion: version,
  );
  final DeviceInfoPlugin info = DeviceInfoPlugin();
  DemoDevice device(String os, {String? model, int? cpus, int? memory}) =>
      DemoDevice(
        platform: here.platform,
        osVersion: os,
        model: model,
        processors: cpus ?? here.processors,
        memoryBytes: memory,
        appName: here.appName,
        appVersion: here.appVersion,
      );
  if (kIsWeb) {
    final WebBrowserInfo w = await info.webBrowserInfo;
    return device(
      w.userAgent ?? here.osVersion,
      cpus: w.hardwareConcurrency,
      memory: w.deviceMemory == null
          ? null
          : (w.deviceMemory! * (1 << 30)).round(),
    );
  }
  switch (defaultTargetPlatform) {
    case TargetPlatform.macOS:
      final MacOsDeviceInfo m = await info.macOsInfo;
      return device(
        'macOS ${m.osRelease.replaceFirst('Version ', '')}',
        model: '${m.modelName} (${m.model}, ${m.arch})',
        cpus: m.activeCPUs,
        memory: m.memorySize,
      );
    case TargetPlatform.iOS:
      final IosDeviceInfo i = await info.iosInfo;
      return device(
        '${i.systemName} ${i.systemVersion}',
        model:
            '${i.modelName} (${i.utsname.machine})'
            '${i.isPhysicalDevice ? '' : ', simulator'}',
        memory: i.physicalRamSize * (1 << 20),
      );
    case TargetPlatform.android:
      final AndroidDeviceInfo a = await info.androidInfo;
      return device(
        'Android ${a.version.release} (SDK ${a.version.sdkInt})',
        model:
            '${a.manufacturer} ${a.model}'
            '${a.isPhysicalDevice ? '' : ', emulator'}',
        memory: a.physicalRamSize * (1 << 20),
      );
    case TargetPlatform.windows:
      final WindowsDeviceInfo w = await info.windowsInfo;
      return device(
        '${w.productName} ${w.displayVersion} (build ${w.buildNumber})',
        model: w.computerName,
        cpus: w.numberOfCores,
        memory: w.systemMemoryInMegabytes * (1 << 20),
      );
    case TargetPlatform.linux:
      final LinuxDeviceInfo l = await info.linuxInfo;
      return device(
        '${l.prettyName} (${here.osVersion})',
        memory: await totalMemoryBytes(),
      );
    case TargetPlatform.fuchsia:
      return here;
  }
}
