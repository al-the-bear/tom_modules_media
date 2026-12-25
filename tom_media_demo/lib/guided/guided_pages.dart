import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../checks/catalogue.dart';
import '../pages/checks_page.dart';
import '../services.dart';
import '../session.dart';
import 'runs.dart';

/// Opens the demo's entry [title] on a page of its own.
typedef OpenEntry =
    void Function(BuildContext context, String title, DemoSession session);

/// The by-hand runs, each with how far it has got.
class GuidedRunsPage extends StatelessWidget {
  const GuidedRunsPage({
    super.key,
    required this.session,
    required this.services,
    required this.options,
    required this.openEntry,
  });

  final DemoSession session;
  final DemoServices services;
  final CheckOptions options;
  final OpenEntry openEntry;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (BuildContext context, _) => ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Each by-hand run of the media modules, step by step: a step the '
          'app does opens its check or screen, a step only you can see asks '
          'what happened. Your notes go into the report.',
        ),
        const SizedBox(height: 8),
        for (final GuidedRun run in guidedRuns)
          ListTile(
            key: ValueKey<String>('run-${run.id}'),
            leading: const Icon(Icons.checklist),
            title: Text(run.title),
            subtitle: Text('${run.where} — ${run.id}'),
            trailing: Text(
              '${run.steps.where((s) => session.step(run.keyOf(s)).done).length}'
              ' of ${run.steps.length}',
            ),
            onTap: () => unawaited(
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (BuildContext context) => GuidedRunPage(
                    run: run,
                    session: session,
                    services: services,
                    options: options,
                    openEntry: openEntry,
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// One run: its steps as a checklist.
class GuidedRunPage extends StatelessWidget {
  const GuidedRunPage({
    super.key,
    required this.run,
    required this.session,
    required this.services,
    required this.options,
    required this.openEntry,
  });

  final GuidedRun run;
  final DemoSession session;
  final DemoServices services;
  final CheckOptions options;
  final OpenEntry openEntry;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(run.title)),
    body: ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Padding(
          padding: const EdgeInsets.all(4),
          child: Text('On: ${run.where}'),
        ),
        for (final GuidedStep step in run.steps)
          StepCard(
            key: ValueKey<String>(run.keyOf(step)),
            stepKey: run.keyOf(step),
            step: step,
            session: session,
            open: () => _open(context, step),
          ),
      ],
    ),
  );

  void _open(BuildContext context, GuidedStep step) {
    final String? target = step.target;
    if (target == null) return;
    if (step.kind == StepKind.check) {
      unawaited(
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (BuildContext context) => CheckPage(
              check: checkNamed(target),
              services: services,
              session: session,
              options: options,
            ),
          ),
        ),
      );
    } else {
      openEntry(context, target, session);
    }
  }
}

/// One step: done or not, the button that opens what it needs, and what
/// the person saw.
class StepCard extends StatefulWidget {
  const StepCard({
    super.key,
    required this.stepKey,
    required this.step,
    required this.session,
    required this.open,
  });

  final String stepKey;
  final GuidedStep step;
  final DemoSession session;
  final VoidCallback open;

  @override
  State<StepCard> createState() => _StepCardState();
}

class _StepCardState extends State<StepCard> {
  late final GuidedStepState _state = widget.session.step(widget.stepKey);
  late final TextEditingController _note = TextEditingController(
    text: _state.note,
  );

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _save() {
    widget.session.updateStep(widget.stepKey, _state);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final GuidedStep step = widget.step;
    final bool asks =
        step.kind == StepKind.observe || step.kind == StepKind.instruct;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Checkbox(
                  value: _state.done,
                  onChanged: (bool? v) {
                    _state.done = v ?? false;
                    _save();
                  },
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(step.text),
                  ),
                ),
                if (step.target != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: TextButton.icon(
                      onPressed: widget.open,
                      icon: Icon(
                        step.kind == StepKind.check
                            ? Icons.play_arrow
                            : Icons.open_in_new,
                      ),
                      label: Text(
                        step.kind == StepKind.check ? 'Check' : step.target!,
                      ),
                    ),
                  ),
              ],
            ),
            if (step.recording)
              Padding(
                padding: const EdgeInsets.only(left: 12, top: 4),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SegmentedButton<StepOutcome>(
                      segments: [
                        for (final StepOutcome o in StepOutcome.values)
                          ButtonSegment(value: o, label: Text(o.label)),
                      ],
                      emptySelectionAllowed: true,
                      selected: {?_state.outcome},
                      onSelectionChanged: (Set<StepOutcome> s) {
                        _state.outcome = s.firstOrNull;
                        _save();
                      },
                    ),
                    FilterChip(
                      label: const Text('file plays to its end'),
                      selected: _state.filePlays ?? false,
                      onSelected: (bool on) {
                        _state.filePlays = on;
                        _save();
                      },
                    ),
                  ],
                ),
              ),
            if (asks || _state.note.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(left: 12, top: 8),
                child: TextField(
                  controller: _note,
                  minLines: 1,
                  maxLines: 6,
                  decoration: const InputDecoration(
                    labelText: 'What you saw',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (String text) {
                    _state.note = text;
                    widget.session.updateStep(widget.stepKey, _state);
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
