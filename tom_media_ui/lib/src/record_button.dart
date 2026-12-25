/// The record button and its states.
library;

import 'package:material_ui/material_ui.dart';

/// Where a recording stands, as the record button shows it.
enum MediaRecordButtonState {
  /// Nothing recorded: the button records.
  idle,

  /// The recorder is starting (a camera's first start takes seconds): the
  /// button waits.
  starting,

  /// Recording: the button stops.
  recording,

  /// Paused: the button stops, a second button goes on.
  paused,

  /// The recording is being finished: the button waits.
  stopping,

  /// Nothing can be recorded here: the button is off and says why.
  unavailable,
}

/// The words the record button shows; English unless given.
final class MediaRecordButtonLabels {
  const MediaRecordButtonLabels({
    this.record = 'Record',
    this.stop = 'Stop',
    this.pause = 'Pause',
    this.resume = 'Resume',
    this.starting = 'Starting…',
    this.stopping = 'Saving…',
  });

  final String record;
  final String stop;
  final String pause;
  final String resume;
  final String starting;
  final String stopping;
}

/// A record button that follows a recording through its states: record,
/// wait while it starts, stop (with pause and resume beside it when
/// [onPause] is given), wait while it is saved. With [elapsed] it shows the
/// time recorded.
class MediaRecordButton extends StatelessWidget {
  const MediaRecordButton({
    super.key,
    required this.state,
    this.onRecord,
    this.onStop,
    this.onPause,
    this.onResume,
    this.elapsed,
    this.unavailableReason,
    this.labels = const MediaRecordButtonLabels(),
  });

  final MediaRecordButtonState state;
  final VoidCallback? onRecord;
  final VoidCallback? onStop;

  /// Given, a pause button stands beside the stop button; left out where
  /// the recorder cannot pause.
  final VoidCallback? onPause;
  final VoidCallback? onResume;

  /// The time recorded, shown beside the button while recording.
  final Duration? elapsed;

  /// Why nothing can be recorded, shown with [MediaRecordButtonState.
  /// unavailable].
  final String? unavailableReason;

  final MediaRecordButtonLabels labels;

  /// [time] as `m:ss`, or `h:mm:ss` from an hour.
  static String formatElapsed(Duration time) {
    final int hours = time.inHours;
    final String minutes = time.inMinutes.remainder(60).toString();
    final String seconds = time.inSeconds
        .remainder(60)
        .toString()
        .padLeft(2, '0');
    return hours > 0
        ? '$hours:${minutes.padLeft(2, '0')}:$seconds'
        : '$minutes:$seconds';
  }

  Widget _waiting(String text) => FilledButton.icon(
    onPressed: null,
    icon: const SizedBox.square(
      dimension: 16,
      child: CircularProgressIndicator(strokeWidth: 2),
    ),
    label: Text(text),
  );

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final ButtonStyle recordStyle = FilledButton.styleFrom(
      backgroundColor: scheme.error,
      foregroundColor: scheme.onError,
    );
    final List<Widget> children = switch (state) {
      MediaRecordButtonState.idle => [
        FilledButton.icon(
          style: recordStyle,
          onPressed: onRecord,
          icon: const Icon(Icons.fiber_manual_record),
          label: Text(labels.record),
        ),
      ],
      MediaRecordButtonState.unavailable => [
        Tooltip(
          message: unavailableReason ?? '',
          child: FilledButton.icon(
            onPressed: null,
            icon: const Icon(Icons.mic_off),
            label: Text(labels.record),
          ),
        ),
      ],
      MediaRecordButtonState.starting => [_waiting(labels.starting)],
      MediaRecordButtonState.stopping => [_waiting(labels.stopping)],
      MediaRecordButtonState.recording || MediaRecordButtonState.paused => [
        FilledButton.icon(
          onPressed: onStop,
          icon: const Icon(Icons.stop),
          label: Text(labels.stop),
        ),
        if (onPause != null) ...[
          const SizedBox(width: 8),
          state == MediaRecordButtonState.paused
              ? OutlinedButton.icon(
                  onPressed: onResume,
                  icon: const Icon(Icons.fiber_manual_record),
                  label: Text(labels.resume),
                )
              : OutlinedButton.icon(
                  onPressed: onPause,
                  icon: const Icon(Icons.pause),
                  label: Text(labels.pause),
                ),
        ],
      ],
    };
    final Duration? time = elapsed;
    final bool running =
        state == MediaRecordButtonState.recording ||
        state == MediaRecordButtonState.paused;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ...children,
        if (running && time != null) ...[
          const SizedBox(width: 12),
          Text(
            formatElapsed(time),
            style: const TextStyle(
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
        if (state == MediaRecordButtonState.unavailable &&
            unavailableReason != null) ...[
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              unavailableReason!,
              style: TextStyle(color: scheme.error),
            ),
          ),
        ],
      ],
    );
  }
}
