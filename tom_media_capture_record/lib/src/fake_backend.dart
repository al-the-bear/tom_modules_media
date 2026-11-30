/// A stand-in for `record` and a host that keeps files in memory.
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:record/record.dart';
import 'package:tom_media_model/tom_media_model.dart';

import 'backend.dart';
import 'host.dart';
import 'platform.dart';
import 'wav.dart';

/// A [RecordHost] whose files are bytes in [files].
final class MemoryRecordHost implements RecordHost {
  MemoryRecordHost({this.missing = const [], this.browser = false});

  /// What [missingPrograms] answers.
  List<String> missing;

  /// Whether recordings are blobs (no path), as in the browser.
  final bool browser;

  /// The files written, by path.
  final Map<String, Uint8List> files = {};

  int _count = 0;

  @override
  Future<String?> newRecordingPath(AudioFileFormat format) async =>
      browser ? null : 'memory/recording_${_count++}.${format.extension}';

  @override
  Future<List<String>> missingPrograms(RecorderPlatform platform) async =>
      List.of(missing);

  @override
  Future<WavSink> openWav(String? path) async =>
      path == null ? MemoryWavSink() : _MemoryFileWavSink(this, path);

  @override
  Future<MediaByteReader?> reader(String location) async {
    final Uint8List? bytes = files[location];
    return bytes == null ? null : MemoryMediaByteReader(bytes);
  }

  @override
  Future<void> delete(String location) async => files.remove(location);
}

final class _MemoryFileWavSink implements WavSink {
  _MemoryFileWavSink(this._host, this._path);

  final MemoryRecordHost _host;
  final String _path;
  final MemoryWavSink _inner = MemoryWavSink();

  @override
  void add(Uint8List pcm16) => _inner.add(pcm16);

  @override
  Future<MediaSource> close(PcmFormat format) async {
    final MediaSource source = await _inner.close(format);
    _host.files[_path] = (source as MediaBytesSource).bytes;
    return MediaSource.file(_path);
  }

  @override
  Future<void> discard() => _inner.discard();
}

/// A [RecordBackend] a test drives: it answers what the test scripted and
/// feeds the session's streams when told to.
final class FakeRecordBackend implements RecordBackend {
  FakeRecordBackend({
    this.host,
    this.granted = true,
    this.grantOnRequest = true,
    List<InputDevice>? devices,
    Set<AudioEncoder>? claimed,
    Set<AudioEncoder>? failing,
    Map<AudioEncoder, Uint8List>? fileContent,
  }) : deviceList =
           devices ?? const [InputDevice(id: 'mic-1', label: 'Built-in')],
       claimed =
           claimed ??
           {
             AudioEncoder.aacLc,
             AudioEncoder.opus,
             AudioEncoder.flac,
             AudioEncoder.wav,
             AudioEncoder.pcm16bits,
           },
       failing = failing ?? {},
       fileContent = fileContent ?? {};

  /// Where a file recording is written at its end, so it can be read back.
  final MemoryRecordHost? host;

  /// Whether recording is allowed now.
  bool granted;

  /// What a request answers; null leaves the dialog unanswered for ever.
  bool? grantOnRequest;

  List<InputDevice> deviceList;

  /// The encoders `isEncoderSupported` says yes to.
  Set<AudioEncoder> claimed;

  /// Encoders that are claimed and then fail to start, as Opus on Apple.
  Set<AudioEncoder> failing;

  /// What a file recording holds, per encoder (a header to read back).
  Map<AudioEncoder, Uint8List> fileContent;

  /// Every call, in order: `start aacLc`, `startStream`, `stop`, `cancel`,
  /// `pause`, `resume`.
  final List<String> calls = [];

  /// The configuration of the last start.
  RecordConfig? lastConfig;
  String? _path;
  bool disposed = false;

  final StreamController<RecordState> _states = StreamController.broadcast(
    sync: true,
  );
  final StreamController<RecordStop> _stops = StreamController.broadcast(
    sync: true,
  );
  final StreamController<Amplitude> _amplitudes = StreamController.broadcast(
    sync: true,
  );
  StreamController<Uint8List>? _stream;
  void Function(RecordConfig config)? _onConfig;

  @override
  Future<bool> hasPermission({required bool request}) async {
    if (granted || !request) return granted;
    final bool? answer = grantOnRequest;
    if (answer == null) return Completer<bool>().future;
    granted = answer;
    return answer;
  }

  @override
  Future<List<InputDevice>> listInputDevices() async => List.of(deviceList);

  @override
  Future<bool> isEncoderSupported(AudioEncoder encoder) async =>
      claimed.contains(encoder);

  /// What the next start throws instead of starting, once.
  Object? startError;

  void _mayStart(AudioEncoder encoder) {
    final Object? error = startError;
    if (error != null) {
      startError = null;
      throw error;
    }
    if (!granted) throw StateError('permission denied');
    if (failing.contains(encoder)) {
      throw StateError('Format conversion is not possible');
    }
  }

  @override
  Future<void> start(RecordConfig config, {required String path}) async {
    calls.add('start ${config.encoder.name}');
    _mayStart(config.encoder);
    lastConfig = config;
    _path = path;
    _states.add(RecordState.record);
  }

  @override
  Future<Stream<Uint8List>> startStream(RecordConfig config) async {
    calls.add('startStream');
    _mayStart(config.encoder);
    lastConfig = config;
    _path = null;
    final StreamController<Uint8List> stream = StreamController<Uint8List>();
    _stream = stream;
    _states.add(RecordState.record);
    return stream.stream;
  }

  /// Raw 16-bit bytes as the microphone delivers them to a stream take.
  void emitBytes(Uint8List bytes) => _stream!.add(bytes);

  /// A level, as `record` reports it while recording to a file.
  void emitAmplitude(double dbfs) =>
      _amplitudes.add(Amplitude(current: dbfs, max: dbfs));

  /// The platform adjusting the take's configuration to its device.
  void adjustConfig(RecordConfig config) => _onConfig?.call(config);

  /// The system pausing or resuming the take (an interruption).
  void emitState(RecordState state) => _states.add(state);

  /// The system ending the take: a call, a lost device, an error.
  Future<void> endBySystem(RecordStopReason reason, {String? error}) async {
    _writeFile();
    final String? path = _path;
    _states.add(RecordState.stop);
    _stops.add(RecordStop(reason: reason, path: path, error: error));
    await _stream?.close();
    _stream = null;
  }

  void _writeFile() {
    final String? path = _path;
    final RecordConfig? config = lastConfig;
    if (path == null || path.isEmpty || config == null) return;
    host?.files[path] = fileContent[config.encoder] ?? Uint8List(0);
  }

  @override
  Future<String?> stop() async {
    calls.add('stop');
    _writeFile();
    final String? path = _path;
    _states.add(RecordState.stop);
    _stops.add(RecordStop(reason: RecordStopReason.stop, path: path));
    await _stream?.close();
    _stream = null;
    return path;
  }

  @override
  Future<void> cancel() async {
    calls.add('cancel');
    final String? path = _path;
    if (path != null) host?.files.remove(path);
    _states.add(RecordState.stop);
    _stops.add(const RecordStop(reason: RecordStopReason.stop));
    await _stream?.close();
    _stream = null;
  }

  @override
  Future<void> pause() async {
    calls.add('pause');
    _states.add(RecordState.pause);
  }

  @override
  Future<void> resume() async {
    calls.add('resume');
    _states.add(RecordState.record);
  }

  @override
  Stream<RecordState> onStateChanged() => _states.stream;

  @override
  Stream<RecordStop> onStopped() => _stops.stream;

  @override
  Stream<Amplitude> onAmplitudeChanged(Duration interval) => _amplitudes.stream;

  @override
  Future<void> setOnConfigChanged(
    void Function(RecordConfig config)? callback,
  ) async => _onConfig = callback;

  @override
  Future<void> dispose() async {
    disposed = true;
    await _states.close();
    await _stops.close();
    await _amplitudes.close();
  }
}
