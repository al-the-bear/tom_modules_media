import 'dart:js_interop';

import 'package:tom_media_capture_camera/web.dart';
import 'package:tom_media_capture_record/web.dart';
import 'package:tom_media_demo_kit/chain.dart' show ChainInbox;
import 'package:tom_media_model_store/web.dart';
import 'package:web/web.dart' as web;

/// Models in the browser's origin-private file system, downloaded once per
/// browser; from [mirror] where given (GitHub's release files carry no CORS
/// headers, so a browser needs a mirror that does).
Future<MediaModelStore> demoModelStore({Uri? mirror}) async =>
    browserModelStore(baseUrl: mirror);

/// The models' mirror unless `MIRROR` names another: the page's own
/// origin, `/models/`, as the demo's server (`tom_media_demo_server`)
/// serves it beside the web build.
Uri? get defaultModelMirror => Uri.base.resolve('/models/');

/// The page address's query as switches: `?run-checks=a,b&save-reports`
/// is `--run-checks=a,b --save-reports`.
List<String> get pageArguments => [
  for (final MapEntry<String, String> q in Uri.base.queryParameters.entries)
    q.value.isEmpty ? '--${q.key}' : '--${q.key}=${q.value}',
];

/// Recordings are blobs; a WAV is held in memory.
Future<RecordHost> createRecordHost() async => WebRecordHost();

/// A video recording is a blob; one thrown away is released.
CameraVideoRecorder createVideoRecorder() =>
    CameraVideoRecorder(discard: releaseRecordingUrl);

/// Offers [text] as a download named [name] and says so.
Future<String> saveExport(String name, String text) async {
  final web.Blob blob = web.Blob(
    [text.toJS].toJS,
    web.BlobPropertyBag(type: 'text/plain;charset=utf-8'),
  );
  final String url = web.URL.createObjectURL(blob);
  final web.HTMLAnchorElement anchor =
      web.document.createElement('a') as web.HTMLAnchorElement
        ..href = url
        ..download = name;
  anchor.click();
  // The click has read the URL; the download goes on without it.
  Future<void>.delayed(
    const Duration(seconds: 1),
    () => web.URL.revokeObjectURL(url),
  ).ignore();
  return 'downloaded as $name';
}

/// The browser keeps no check log; the lines are on the console.
Future<void Function(String line)> openCheckLog() async => (String line) {};

/// A page has no folder of its own: a file is opened by its URL.
Future<ChainInbox?> demoInbox() async => null;

/// A page is not ended; the check's lines are on the console.
void exitApp(int code) {}
