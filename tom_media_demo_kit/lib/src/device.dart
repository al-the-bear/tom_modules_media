import 'device_here.dart';

/// The device a report was made on, put at the top of every report so that
/// a figure is never read without the machine it was measured on.
///
/// A host fills in what it can find out: the demo application asks the
/// platform for the model and the memory; an example takes [DemoDevice.here],
/// which knows what Dart itself can say.
final class DemoDevice {
  const DemoDevice({
    required this.platform,
    required this.osVersion,
    this.model,
    this.processors,
    this.memoryBytes,
    this.appName,
    this.appVersion,
  });

  /// What Dart says about the machine it runs on: the platform, the
  /// operating system's version and the number of processors (none in a
  /// browser, which reports its user agent as the version).
  factory DemoDevice.here({String? appName, String? appVersion}) =>
      deviceHere(appName: appName, appVersion: appVersion);

  /// `macOS`, `iOS`, `Android`, `Windows`, `Linux` or `Web`.
  final String platform;

  /// The operating system's own version string.
  final String osVersion;

  /// The machine, when the platform names it (`MacBookPro18,3`, `Pixel 8`).
  final String? model;

  /// The number of processors, when known.
  final int? processors;

  /// The memory of the machine in bytes, when known.
  final int? memoryBytes;

  /// The application the report comes from, and its version.
  final String? appName;
  final String? appVersion;

  /// The device as lines of text, for the top of a report.
  String toText() => [
    'Platform: $platform',
    'OS: $osVersion',
    if (model != null) 'Model: $model',
    if (processors != null) 'Processors: $processors',
    if (memoryBytes != null)
      'Memory: ${(memoryBytes! / (1 << 30)).toStringAsFixed(1)} GB',
    if (appName != null || appVersion != null)
      'App: ${[appName, appVersion].whereType<String>().join(' ')}',
  ].join('\n');

  Map<String, Object?> toJson() => {
    'platform': platform,
    'osVersion': osVersion,
    'model': ?model,
    'processors': ?processors,
    'memoryBytes': ?memoryBytes,
    'appName': ?appName,
    'appVersion': ?appVersion,
  };
}
