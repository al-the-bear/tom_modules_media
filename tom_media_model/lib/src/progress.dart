/// Progress of an operation that takes time.
library;

import 'json.dart';

/// How far an operation is: the media time worked through, and the total
/// where it is known.
final class MediaProgress {
  const MediaProgress({required this.done, this.total, this.note});

  /// Reads the JSON form written by [toJson].
  factory MediaProgress.fromJson(JsonMap json) => MediaProgress(
    done: jsonDuration(json, 'doneMs'),
    total: jsonOptionalDuration(json, 'totalMs'),
    note: jsonOptional<String>(json, 'note'),
  );

  /// The media time (or, for a download, nothing: see [fraction]) done.
  final Duration done;

  /// The whole, where it is known.
  final Duration? total;

  /// What is being done, where an operation has stages ("loading the model").
  final String? note;

  /// [done] of [total] between 0 and 1; null when the total is unknown or
  /// zero.
  double? get fraction {
    final Duration? whole = total;
    if (whole == null || whole <= Duration.zero) {
      return null;
    }
    return (done.inMicroseconds / whole.inMicroseconds).clamp(0.0, 1.0);
  }

  JsonMap toJson() => {
    'doneMs': durationToJson(done),
    if (total != null) 'totalMs': durationToJson(total!),
    if (note != null) 'note': note,
  };

  @override
  bool operator ==(Object other) =>
      other is MediaProgress &&
      other.done == done &&
      other.total == total &&
      other.note == note;

  @override
  int get hashCode => Object.hash(done, total, note);

  @override
  String toString() =>
      'MediaProgress($done${total == null ? '' : ' of $total'}'
      '${note == null ? '' : ', $note'})';
}

/// Told as an operation advances.
typedef MediaProgressCallback = void Function(MediaProgress progress);
