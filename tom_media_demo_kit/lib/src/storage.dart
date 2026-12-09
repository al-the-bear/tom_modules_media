/// Where the demo opens files from and saves them to: a seam the host
/// fills (a GitHub repository, a folder on this device), so the kit's
/// screens depend on no storage package.
library;

import 'dart:typed_data';

import 'package:tom_media_model/tom_media_model.dart' show MediaSource;

/// A place to open media from and save results to.
///
/// Every name and path is relative to the place's own folder and
/// `/`-separated. A save goes into the folder of this device and today
/// (the host decides its layout) and answers where it went, in words.
abstract interface class DemoStorage {
  /// The place in words, for the screen: `GitHub al-the-bear/x,
  /// tom_media_demo/` or a folder's path.
  String get description;

  /// The media files kept there (sound and video, by extension), with
  /// their paths.
  Future<List<String>> listMedia();

  /// The file at [path], as a source an extractor reads (fetched to this
  /// device first where it is remote).
  Future<MediaSource> open(String path);

  /// Saves [bytes] as [name]; answers where, in words.
  Future<String> save(String name, Uint8List bytes);

  /// Saves the file [source] names (a recording) as [name]; answers
  /// where, in words. Refused, with the reason, where the place takes no
  /// file that large.
  Future<String> saveSource(String name, MediaSource source);
}

/// The extensions of the media files [DemoStorage.listMedia] lists.
const Set<String> demoMediaExtensions = {
  'wav', 'flac', 'mp3', 'm4a', 'aac', 'ogg', 'opus', 'webm', //
  'mp4', 'mov', 'mkv', 'm4v', '3gp',
};

/// Whether [path] names a media file.
bool isDemoMedia(String path) {
  final int dot = path.lastIndexOf('.');
  return dot > 0 &&
      demoMediaExtensions.contains(path.substring(dot + 1).toLowerCase());
}
