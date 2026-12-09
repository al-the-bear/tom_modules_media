import 'dart:convert';

import '../guided/runs.dart';
import '../session.dart';

/// A device's report: the device page, every check with its lines and the
/// time it took, and the person's notes on the guided steps, as Markdown
/// and as JSON. An agent writes it into the research document's
/// *Unmeasured, by hand* rows.
final class RunReport {
  RunReport(this.session, {DateTime? at}) : at = at ?? DateTime.now();

  final DemoSession session;

  /// When the report was made.
  final DateTime at;

  /// The file name without extension: platform, model and time, so the
  /// reports of several devices lie side by side.
  String get fileStem {
    final String device = [
      session.device.platform,
      ?session.device.model,
    ].join('_');
    final String time = at
        .toUtc()
        .toIso8601String()
        .replaceAll(RegExp(r'[-:]'), '')
        .substring(0, 13);
    final String name = device
        .replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return 'tom_media_report_${name}_${time}Z';
  }

  /// Every check line of the session, in the order the checks ran.
  List<String> get lines => [
    for (final Map<String, Object?> c in session.checks)
      for (final Object? l in (c['lines'] as List<Object?>?) ?? const []) '$l',
  ];

  Map<String, Object?> toJson() => {
    'report': 'tom_media_demo',
    'at': at.toUtc().toIso8601String(),
    'started': session.started.toUtc().toIso8601String(),
    'device': session.device.toJson(),
    'checks': [
      for (final Map<String, Object?> c in session.checks)
        {
          for (final MapEntry<String, Object?> e in c.entries)
            if (e.key != 'text' && e.key != 'device') e.key: e.value,
        },
    ],
    'guided': [
      for (final GuidedRun run in guidedRuns)
        if (_touched(run))
          {
            'run': run.id,
            'title': run.title,
            'steps': [
              for (final GuidedStep s in run.steps)
                {
                  'step': s.id,
                  'text': s.text,
                  ...session.step(run.keyOf(s)).toJson(),
                },
            ],
          },
    ],
  };

  String toMarkdown() {
    final StringBuffer b = StringBuffer()
      ..writeln('# Tom Media Demo report')
      ..writeln()
      ..writeln(
        'Made ${at.toUtc().toIso8601String()}, run started '
        '${session.started.toUtc().toIso8601String()}.',
      )
      ..writeln()
      ..writeln('## Device')
      ..writeln()
      ..writeln('```text')
      ..writeln(session.device.toText())
      ..writeln('```')
      ..writeln()
      ..writeln('## Checks')
      ..writeln();
    if (session.checks.isEmpty) b.writeln('No check was run.\n');
    for (final Map<String, Object?> c in session.checks) {
      final List<Object?> failures =
          (c['failures'] as List<Object?>?) ?? const [];
      final int? ms = c['elapsedMs'] as int?;
      b
        ..writeln('### ${c['title']}')
        ..writeln()
        ..writeln(
          '${failures.isEmpty ? 'Passed' : '${failures.length} failed'}, '
          '${c['at']}'
          '${ms == null ? '' : ', took ${(ms / 1000).toStringAsFixed(1)} s'}.',
        );
      for (final Object? f in failures) {
        b.writeln('- $f');
      }
      b
        ..writeln()
        ..writeln('```text');
      for (final Object? l in (c['lines'] as List<Object?>?) ?? const []) {
        b.writeln(l);
      }
      b
        ..writeln('```')
        ..writeln();
    }
    b
      ..writeln('## Guided runs')
      ..writeln();
    final List<GuidedRun> touched = guidedRuns.where(_touched).toList();
    if (touched.isEmpty) b.writeln('No guided step was noted.\n');
    for (final GuidedRun run in touched) {
      b
        ..writeln('### ${run.title} (`${run.id}`)')
        ..writeln();
      for (final GuidedStep s in run.steps) {
        final GuidedStepState st = session.step(run.keyOf(s));
        final List<String> seen = [
          ?st.outcome?.label,
          if (st.filePlays != null)
            st.filePlays! ? 'the file plays' : 'the file does not play',
          if (st.at != null) 'at ${st.at!.toUtc().toIso8601String()}',
        ];
        b.writeln(
          '- [${st.done ? 'x' : ' '}] ${s.text}'
          '${seen.isEmpty ? '' : ' — ${seen.join(', ')}'}',
        );
        if (st.note.isNotEmpty) {
          for (final String line in st.note.split('\n')) {
            b.writeln('  > $line');
          }
        }
      }
      b.writeln();
    }
    b
      ..writeln('## Every check line')
      ..writeln()
      ..writeln('```text');
    for (final String l in lines) {
      b.writeln(l);
    }
    b.writeln('```');
    return b.toString();
  }

  String toJsonText() => const JsonEncoder.withIndent('  ').convert(toJson());

  bool _touched(GuidedRun run) =>
      run.steps.any((GuidedStep s) => !session.step(run.keyOf(s)).isEmpty);
}
