/// The recorders and their sessions.
library;

import 'package:tom_media_model/tom_media_model.dart';

import 'capabilities.dart';
import 'permission.dart';

/// Where a recording session stands.
enum RecordingState { recording, paused, stopped }

/// Why a recording session ended.
enum RecordingEndReason {
  /// [RecordingSession.stop] was called.
  stopped,

  /// [RecordingSession.cancel] was called; nothing was kept.
  cancelled,

  /// The system took the device: a call, another program, the application
  /// sent to the background.
  interrupted,

  /// The device went away (unplugged, switched off) and no other took its
  /// place.
  deviceLost,

  /// The permission to record was withdrawn while recording.
  permissionRevoked,

  /// The platform failed.
  failed,
}

/// How a recording session ended, and in words why when it was not the
/// application's own [RecordingSession.stop] or [RecordingSession.cancel].
final class RecordingEnd {
  const RecordingEnd(this.reason, [this.message]);

  final RecordingEndReason reason;

  /// The platform's own words, where it gave any.
  final String? message;

  /// Whether the session ended without the application asking.
  bool get bySystem =>
      reason != RecordingEndReason.stopped &&
      reason != RecordingEndReason.cancelled;

  @override
  bool operator ==(Object other) =>
      other is RecordingEnd &&
      other.reason == reason &&
      other.message == message;

  @override
  int get hashCode => Object.hash(reason, message);

  @override
  String toString() =>
      message == null ? reason.name : '${reason.name}: $message';
}

/// A recording in progress. It ends with [stop], which gives the recording,
/// or with [cancel], which throws it away.
abstract interface class RecordingSession {
  RecordingState get state;

  /// How long has been recorded, pauses left out.
  Duration get elapsed;

  /// The level of the sound, about ten times a second while recording; a
  /// broadcast stream that ends with the session. Empty for a video recorded
  /// without sound.
  Stream<AudioLevel> get levels;

  /// Holds the recording. A [MediaUnavailable] when the recorder cannot
  /// pause.
  Future<void> pause();

  /// Goes on after [pause].
  Future<void> resume();

  /// Completes once the session has ended: by [stop] or [cancel], or by the
  /// system (an interruption, a lost device, a withdrawn permission). After a
  /// system end [stop] still gives what was recorded up to then.
  Future<RecordingEnd> get ended;

  /// Ends the recording and gives it, with its format as recorded. After the
  /// system ended the session it gives what was kept, or throws a
  /// [MediaFailed] when nothing was.
  Future<MediaRecording> stop();

  /// Ends the recording and deletes what was recorded.
  Future<void> cancel();
}

/// An audio recording in progress.
abstract interface class AudioRecordingSession implements RecordingSession {
  /// The raw samples while recording, for a live transcript or analysis; a
  /// broadcast stream that ends with the session. The chunks say their own
  /// format, which is the device's and need not be the one asked for.
  Stream<AudioChunk> get samples;
}

/// What every recorder answers.
abstract interface class MediaRecorder {
  /// The permission to record; with [request] the user is asked when it is
  /// not determined. An unanswered dialog ends after [timeout] with
  /// [MediaPermissionState.notDetermined] instead of waiting for ever.
  Future<MediaPermissionState> permission({
    bool request = false,
    Duration timeout = const Duration(seconds: 60),
    TomCancellationToken cancel = TomCancellationToken.none,
  });

  /// The devices to record from, the system's default first.
  Future<List<MediaDevice>> devices({
    TomCancellationToken cancel = TomCancellationToken.none,
  });

  /// Releases what the recorder holds; a session still open is cancelled.
  Future<void> dispose();
}

/// Records sound from a microphone.
abstract interface class MediaAudioRecorder implements MediaRecorder {
  /// What can be recorded here; asked before anything is started.
  Future<AudioRecorderCapabilities> capabilities({
    TomCancellationToken cancel = TomCancellationToken.none,
  });

  /// Starts recording. Throws a [MediaException]: permission refused, no
  /// device, a format this platform does not record, or unavailable.
  Future<AudioRecordingSession> start(
    AudioRecordingSettings settings, {
    TomCancellationToken cancel = TomCancellationToken.none,
  });
}

/// Records video, with sound when asked, from a camera.
abstract interface class MediaVideoRecorder implements MediaRecorder {
  /// What can be recorded here; asked before anything is started.
  Future<VideoRecorderCapabilities> capabilities({
    TomCancellationToken cancel = TomCancellationToken.none,
  });

  /// Opens the camera and starts recording; the first start of a camera can
  /// take seconds, which [onProgress] is told of. Throws a [MediaException].
  Future<RecordingSession> start(
    VideoRecordingSettings settings, {
    MediaProgressCallback? onProgress,
    TomCancellationToken cancel = TomCancellationToken.none,
  });
}
