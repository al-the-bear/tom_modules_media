import 'package:tom_media_model_store/web.dart';

/// Models in the browser's origin-private file system; from [mirror] where
/// given (GitHub's release files carry no CORS headers, so a browser needs a
/// mirror that does).
Future<MediaModelStore> exampleModelStore({Uri? mirror}) async =>
    browserModelStore(baseUrl: mirror);
