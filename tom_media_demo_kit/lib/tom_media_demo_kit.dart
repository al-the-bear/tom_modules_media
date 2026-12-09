/// What every screen and check of the kit shares: the fixtures, the device
/// a report was made on, the report, and the page that runs a check.
///
/// The modules' screens and checks are libraries of their own
/// (`record.dart`, `camera.dart`, `extract.dart`, `transcribe.dart`,
/// `analysis.dart`, `chain.dart`), each over the API packages: the host
/// passes in the implementations it has.
library;

export 'src/check_lines.dart';
export 'src/check_page.dart';
export 'src/device.dart';
export 'src/fixtures.dart';
export 'src/report.dart';
export 'src/storage.dart';
