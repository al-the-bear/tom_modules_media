import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:tom_media_demo_kit/tom_media_demo_kit.dart';

import 'session_store.dart';

/// What a person saw at a guided step they observe: whether a recording
/// went on, paused or ended, and whether its file plays.
enum StepOutcome {
  wentOn('went on'),
  paused('paused'),
  ended('ended');

  const StepOutcome(this.label);
  final String label;
}

/// A guided step as the person left it.
final class GuidedStepState {
  GuidedStepState({
    this.done = false,
    this.outcome,
    this.filePlays,
    this.note = '',
    this.at,
  });

  factory GuidedStepState.fromJson(Map<String, Object?> json) =>
      GuidedStepState(
        done: json['done'] == true,
        outcome: StepOutcome.values
            .where((StepOutcome o) => o.name == json['outcome'])
            .firstOrNull,
        filePlays: json['filePlays'] as bool?,
        note: (json['note'] as String?) ?? '',
        at: json['at'] == null ? null : DateTime.parse(json['at']! as String),
      );

  bool done;
  StepOutcome? outcome;

  /// Whether the saved file plays to its end; null: not looked at.
  bool? filePlays;
  String note;

  /// When the step was last changed.
  DateTime? at;

  bool get isEmpty =>
      !done && outcome == null && filePlays == null && note.isEmpty;

  Map<String, Object?> toJson() => {
    'done': done,
    'outcome': ?outcome?.name,
    'filePlays': ?filePlays,
    if (note.isNotEmpty) 'note': note,
    'at': ?at?.toUtc().toIso8601String(),
  };
}

/// What one run of the demo on a device holds: the device, every check's
/// result (as the JSON a report keeps, so a restart loses none), and the
/// person's notes on the guided steps. Saved on the device after every
/// change, where a store is given.
final class DemoSession extends ChangeNotifier {
  DemoSession(this.device, {this.store, DateTime? started})
    : started = started ?? DateTime.now();

  /// The session saved by [store] earlier, or a new one.
  static Future<DemoSession> open(
    DemoDevice device, {
    SessionStore? store,
  }) async {
    final DemoSession session = DemoSession(device, store: store);
    final String? text = await store?.read();
    if (text != null) {
      try {
        session._restore(
          (jsonDecode(text) as Map<Object?, Object?>).cast<String, Object?>(),
        );
      } on FormatException {
        // A file that no longer reads is a fresh start, not a crash.
      }
    }
    return session;
  }

  final DemoDevice device;
  final SessionStore? store;
  DateTime started;

  final List<Map<String, Object?>> _checks = [];
  final Map<String, GuidedStepState> _steps = {};

  /// Every check result of this session, oldest first, as JSON: `title`,
  /// `tag`, `at`, `elapsedMs`, `passed`, `failures`, `lines`, `report`,
  /// `text`.
  List<Map<String, Object?>> get checks => List.unmodifiable(_checks);

  /// The person's state of each guided step, by step id.
  Map<String, GuidedStepState> get steps => Map.unmodifiable(_steps);

  void addReport(DemoReport report) {
    _checks.add({...report.toJson(), 'text': report.toText()});
    _changed();
  }

  /// The step [id]'s state (a new one when it has none).
  GuidedStepState step(String id) => _steps[id] ?? GuidedStepState();

  void updateStep(String id, GuidedStepState state) {
    state.at = DateTime.now();
    if (state.isEmpty) {
      _steps.remove(id);
    } else {
      _steps[id] = state;
    }
    _changed();
  }

  /// Forgets every result and note: a new run on this device.
  void clear() {
    _checks.clear();
    _steps.clear();
    started = DateTime.now();
    _changed();
  }

  Map<String, Object?> toJson() => {
    'started': started.toUtc().toIso8601String(),
    'checks': _checks,
    'steps': {
      for (final MapEntry<String, GuidedStepState> e in _steps.entries)
        e.key: e.value.toJson(),
    },
  };

  void _restore(Map<String, Object?> json) {
    if (json['started'] case final String s) started = DateTime.parse(s);
    for (final Object? c in (json['checks'] as List<Object?>?) ?? const []) {
      _checks.add((c! as Map<Object?, Object?>).cast<String, Object?>());
    }
    final Map<Object?, Object?> steps =
        (json['steps'] as Map<Object?, Object?>?) ?? const {};
    for (final MapEntry<Object?, Object?> e in steps.entries) {
      _steps[e.key! as String] = GuidedStepState.fromJson(
        (e.value! as Map<Object?, Object?>).cast<String, Object?>(),
      );
    }
  }

  Future<void> _saving = Future<void>.value();

  /// Done when every change so far is on the device.
  Future<void> get saved => _saving;

  void _changed() {
    notifyListeners();
    final SessionStore? s = store;
    if (s == null) return;
    // One write after another: two at once would share the temporary file.
    // Each writes the session as it is when its turn comes.
    _saving = _saving.then((_) => s.write(jsonEncode(toJson())));
    unawaited(_saving);
  }
}
