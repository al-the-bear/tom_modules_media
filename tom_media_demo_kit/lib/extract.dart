/// Extraction: the screen, the check and the long-file measurement of the
/// extraction examples and the demo application.
///
/// Everything here takes a `MediaExtractor` (the `tom_media_extract`
/// interface): the host constructs the implementation it has
/// (`PlatformMediaExtractor()` from `tom_media_extract_platform`) and
/// passes it in, so taking the kit adds no plugin to it.
///
/// - Widgets: [ExtractFixtureView] (a fixture's facts, tone and thumbnails),
///   [ExtractionCheckPage] (the check on a `DemoCheckPage`).
/// - Checks: [runExtractionCheck] giving an [ExtractionCheck],
///   [measureLongRead] giving a [LongReadMeasure].
/// - Fixtures and measures: [extractFixtures], [loadExtractFixture],
///   [frameNumber], [toneOf], [phaseErrorMs], [samplesOf].
library;

import 'src/extract/check.dart';
import 'src/extract/check_page.dart';
import 'src/extract/fixture_view.dart';
import 'src/extract/fixtures.dart';
import 'src/extract/long_read.dart';
import 'src/extract/signal.dart';

export 'src/extract/check.dart';
export 'src/extract/check_page.dart';
export 'src/extract/fixture_view.dart';
export 'src/extract/fixtures.dart';
export 'src/extract/long_read.dart';
export 'src/extract/signal.dart';
