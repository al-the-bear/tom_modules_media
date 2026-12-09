/// `tom_media_build` — started by `ci.sh`.
///
/// ```bash
/// ./ci.sh :all
/// ```
library;

import 'package:tom_media_build/tom_media_build.dart';

Future<void> main(List<String> args) async {
  // runToCompletion sets the exit code and never calls exit(), so the summary
  // line stays the last line of output.
  await mediaCiRunner().runToCompletion(args);
}
