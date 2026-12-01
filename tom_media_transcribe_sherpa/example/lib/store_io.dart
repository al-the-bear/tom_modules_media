import 'package:path_provider/path_provider.dart';
import 'package:tom_media_model_store/io.dart';

/// Models in `models/` of the application's support directory, kept across
/// starts; from [mirror] where given.
Future<MediaModelStore> exampleModelStore({Uri? mirror}) async {
  final String support = (await getApplicationSupportDirectory()).path;
  return folderModelStore('$support/models', baseUrl: mirror);
}
