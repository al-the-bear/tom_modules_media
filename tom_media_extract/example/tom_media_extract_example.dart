// Extraction as an application writes it, against the interface. The fake
// of `testing.dart` stands in for `tom_media_extract_platform`.
import 'package:tom_media_extract/testing.dart';

Future<void> main() async {
  const source = MediaSource.file('talk.mp4');
  const webm = MediaSource.file('browser.webm');
  // The fake is told which file it cannot read, as AVFoundation cannot read
  // WebM.
  final MediaExtractor extract = FakeMediaExtractor()
    ..unsupported[webm] = 'AVFoundation finds no track';

  final can = await extract.capabilities();
  if (!can.available) {
    print('Cannot extract: ${can.reason}');
    return;
  }

  final MediaInfo info = await extract.info(source);
  print('${info.container}, ${info.duration}, ${info.width}x${info.height}');

  // The sound in chunks: a long file is never held whole.
  int frames = 0;
  await for (final AudioChunk chunk in extract.audio(
    source,
    format: PcmFormat.speech,
    onProgress: (p) => print('sound ${p.fraction}'),
  )) {
    frames += chunk.frames;
  }
  print('$frames sample frames at 16 kHz');

  final MediaFrame frame = await extract.frame(
    source,
    at: const Duration(seconds: 3),
  );
  print('frame at ${frame.time}: ${frame.width}x${frame.height}');

  final strip = await extract.thumbnails(source, count: 5);
  print('strip at ${strip.map((f) => f.time.inSeconds).join(', ')} s');

  try {
    await extract.info(webm);
  } on MediaUnsupported catch (error) {
    print('${error.message} (${error.detail})');
  }
  await extract.dispose();
}
