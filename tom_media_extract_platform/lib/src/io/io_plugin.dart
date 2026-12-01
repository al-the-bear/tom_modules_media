/// The half of the platforms with a file system, registered by Flutter's
/// plugin registration on Android, iOS, Linux, macOS and Windows.
library;

import 'package:tom_media_model/io.dart';

import '../backend.dart';
import '../extractor.dart';

/// Registers the native backend, with a reader of the device's files, as
/// every new extractor's default: the sound's lead-in and codec grid are
/// then read from the file itself.
class TomMediaExtractPlatformIo {
  static void registerWith() {
    PlatformMediaExtractor.defaultBackend = ChannelExtractBackend(
      fileReader: FileMediaByteReader.open,
    );
  }
}
