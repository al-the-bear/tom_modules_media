/// The calls the recorder makes into `record`, behind an interface so a
/// test can stand in for the platform.
library;

import 'dart:typed_data';

import 'package:record/record.dart';

/// What [RecordAudioRecorder] asks of `record`.
abstract interface class RecordBackend {
  Future<bool> hasPermission({required bool request});
  Future<List<InputDevice>> listInputDevices();
  Future<bool> isEncoderSupported(AudioEncoder encoder);

  /// Starts recording into a file at [path] (ignored in the browser).
  Future<void> start(RecordConfig config, {required String path});

  /// Starts recording into a stream of raw bytes.
  Future<Stream<Uint8List>> startStream(RecordConfig config);

  /// Ends the take; gives its file (a blob URL in the browser), or null.
  Future<String?> stop();

  /// Ends the take and deletes its file.
  Future<void> cancel();
  Future<void> pause();
  Future<void> resume();

  /// The take's states: recording, paused by anyone, stopped by anyone.
  Stream<RecordState> onStateChanged();

  /// Why each take ended, the platform's own end included.
  Stream<RecordStop> onStopped();

  /// The level, every [interval] while recording.
  Stream<Amplitude> onAmplitudeChanged(Duration interval);

  /// Called when the platform adjusted the configuration to its device.
  Future<void> setOnConfigChanged(void Function(RecordConfig config)? callback);

  Future<void> dispose();
}

/// The [RecordBackend] of the real platform: `record`'s `AudioRecorder`.
final class PluginRecordBackend implements RecordBackend {
  PluginRecordBackend([AudioRecorder? recorder])
    : _recorder = recorder ?? AudioRecorder();

  final AudioRecorder _recorder;

  @override
  Future<bool> hasPermission({required bool request}) =>
      _recorder.hasPermission(request: request);

  @override
  Future<List<InputDevice>> listInputDevices() => _recorder.listInputDevices();

  @override
  Future<bool> isEncoderSupported(AudioEncoder encoder) =>
      _recorder.isEncoderSupported(encoder);

  @override
  Future<void> start(RecordConfig config, {required String path}) =>
      _recorder.start(config, path: path);

  @override
  Future<Stream<Uint8List>> startStream(RecordConfig config) =>
      _recorder.startStream(config);

  @override
  Future<String?> stop() => _recorder.stop();

  @override
  Future<void> cancel() => _recorder.cancel();

  @override
  Future<void> pause() => _recorder.pause();

  @override
  Future<void> resume() => _recorder.resume();

  @override
  Stream<RecordState> onStateChanged() => _recorder.onStateChanged();

  @override
  Stream<RecordStop> onStopped() => _recorder.onStopped();

  @override
  Stream<Amplitude> onAmplitudeChanged(Duration interval) =>
      _recorder.onAmplitudeChanged(interval);

  @override
  Future<void> setOnConfigChanged(
    void Function(RecordConfig config)? callback,
  ) => _recorder.setOnConfigChanged(callback);

  @override
  Future<void> dispose() => _recorder.dispose();
}
