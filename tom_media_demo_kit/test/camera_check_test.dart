import 'package:flutter/widgets.dart' show Size;
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_media_demo_kit/camera.dart';

void main() {
  test('the picture size is written as its figures, not through toString', () {
    expect(demoPictureSize(const Size(1280, 720)), '1280x720');
    expect(demoPictureSize(const Size(719.6, 1280.2)), '720x1280');
    expect(demoPictureSize(null), isNull);
  });
}
