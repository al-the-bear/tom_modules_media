import 'package:flutter_test/flutter_test.dart';
import 'package:tom_media_demo_kit/tom_media_demo_kit.dart';

void main() {
  final DemoCheckValues result = DemoCheckValues(
    report: {
      'a.mp4': {'ok': true},
      'b.mov': 'refused',
    },
    failures: ['b.mov: refused'],
  );

  test('the whole report on one line, then the failures', () {
    expect(demoCheckLines('RECORD_CHECK', result), [
      'RECORD_CHECK {"a.mp4":{"ok":true},"b.mov":"refused"}',
      'RECORD_CHECK_FAILURES ["b.mov: refused"]',
    ]);
  });

  test('one object per entry (the extraction check)', () {
    expect(
      demoCheckLines(
        'EXTRACT_CHECK',
        result,
        style: DemoCheckLineStyle.entryObject,
      ),
      [
        'EXTRACT_CHECK {"a.mp4":{"ok":true}}',
        'EXTRACT_CHECK {"b.mov":"refused"}',
        'EXTRACT_CHECK_FAILURES ["b.mov: refused"]',
      ],
    );
  });

  test('one keyed line per entry, without the failures line', () {
    expect(
      demoCheckLines(
        'ANALYSIS_CHECK',
        result,
        style: DemoCheckLineStyle.keyedEntries,
        failuresLine: false,
      ),
      ['ANALYSIS_CHECK a.mp4 {"ok":true}', 'ANALYSIS_CHECK b.mov "refused"'],
    );
  });

  test('a report keeps its lines and time and puts them in its text', () {
    final DemoReport report = DemoReport(
      title: 'Recording',
      result: result,
      tag: 'RECORD_CHECK',
      lines: demoCheckLines('RECORD_CHECK', result),
      elapsed: const Duration(milliseconds: 1234),
    );
    expect(report.toJson()['lines'], hasLength(2));
    expect(report.toJson()['elapsedMs'], 1234);
    expect(report.toText(), contains('Took: 1.2 s'));
    expect(
      report.toText(),
      contains('RECORD_CHECK_FAILURES ["b.mov: refused"]'),
    );
  });
}
