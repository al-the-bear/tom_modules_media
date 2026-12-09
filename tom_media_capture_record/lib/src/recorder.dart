/// The audio recorder over `record`.
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/services.dart' show PlatformException;
import 'package:record/record.dart';
import 'package:tom_media_capture/tom_media_capture.dart';

import 'backend.dart';
import 'host.dart';
import 'platform.dart';
import 'wav.dart';
import 'within.dart';

/// Records sound with the `record` plugin on macOS, Windows, Linux, iOS,
/// Android and the web.
///
/// - **Formats are tested by starting.** [capabilities] starts each format
///   the platform offers for an instant and keeps those that started: a
///   platform may say it encodes a format and then fail (Opus on Apple's
///   platforms is left out for that reason). Without the permission to
///   record the test cannot run; the formats the platform claims are then
///   offered and tested at [start], and one that fails there is dropped.
/// - **AAC-LC in M4A and WAV** are recorded on every native platform, Opus
///   (in WebM) and WAV in the browser; Opus and FLAC where the platform has
///   them.
/// - **WAV is written by this package** from the raw sample stream, so it is
///   recorded on Linux without `ffmpeg`, and a WAV recording delivers its
///   samples while it runs ([AudioRecordingSession.samples]). The other
///   formats are encoded by the platform; their sample stream stays empty.
/// - **The format as recorded** is read back from the file's header: a mono
///   microphone records mono whatever was asked.
/// - **On Linux** `record` runs `parecord` (and `pactl` for the devices)
///   and encodes with `ffmpeg`; a missing program is reported by
///   [capabilities] in words, and without `ffmpeg` only WAV is offered.
final class RecordAudioRecorder implements MediaAudioRecorder {
  RecordAudioRecorder({
    required RecordHost host,
    RecordBackend? backend,
    RecorderPlatform? platform,
    this.levelInterval = const Duration(milliseconds: 100),
  }) : _host = host,
       _backend = backend ?? PluginRecordBackend(),
       _platform = platform ?? RecorderPlatform.current;

  final RecordHost _host;
  final RecordBackend _backend;
  final RecorderPlatform? _platform;

  /// How often a session reports the level.
  final Duration levelInterval;

  AudioRecorderCapabilities? _capabilities;

  /// The formats that started once; the others offered are still to be
  /// tested by starting.
  final Set<AudioFileFormat> _verified = {};

  /// The formats that were claimed and then did not start.
  final Set<AudioFileFormat> _failed = {};
  bool _asked = false;
  bool _disposed = false;
  _RecordSession? _session;

  void _check(TomCancellationToken cancel, String operation) {
    if (cancel.isCancelled) {
      throw TomOperationCancelled(operation, cancel.reason);
    }
    if (_disposed) {
      throw const MediaFailed('The recorder has been disposed.');
    }
  }

  @override
  Future<MediaPermissionState> permission({
    bool request = false,
    Duration timeout = const Duration(seconds: 60),
    TomCancellationToken cancel = TomCancellationToken.none,
  }) async {
    _check(cancel, 'permission');
    final RecorderPlatform? platform = _platform;
    if (platform == null || !platform.asksPermission) {
      return MediaPermissionState.notApplicable;
    }
    if (await _backend.hasPermission(request: false)) {
      return MediaPermissionState.granted;
    }
    if (!request) {
      return _asked
          ? MediaPermissionState.denied
          : MediaPermissionState.notDetermined;
    }
    // `record` does not return while the system's dialog is open: an
    // unanswered dialog ends after [timeout] instead.
    final bool? answer = await within(
      _backend.hasPermission(request: true),
      timeout,
      cancel,
    );
    _check(cancel, 'permission');
    if (answer == null) return MediaPermissionState.notDetermined;
    _asked = true;
    return answer ? MediaPermissionState.granted : MediaPermissionState.denied;
  }

  @override
  Future<List<MediaDevice>> devices({
    TomCancellationToken cancel = TomCancellationToken.none,
  }) async {
    _check(cancel, 'devices');
    final List<InputDevice> found;
    try {
      found = await _backend.listInputDevices();
    } on Object catch (error) {
      throw _mapError(error, 'The microphones could not be listed.');
    }
    return [
      for (final InputDevice device in found)
        MediaDevice(
          id: device.id,
          label: device.label,
          kind: MediaDeviceKind.microphone,
        ),
    ];
  }

  Future<bool> _mayRecord() async {
    final RecorderPlatform? platform = _platform;
    if (platform == null || !platform.asksPermission) return true;
    return _backend.hasPermission(request: false);
  }

  @override
  Future<AudioRecorderCapabilities> capabilities({
    TomCancellationToken cancel = TomCancellationToken.none,
  }) async {
    _check(cancel, 'capabilities');
    final AudioRecorderCapabilities? known = _capabilities;
    if (known != null) return known;
    final RecorderPlatform? platform = _platform;
    if (platform == null) {
      return const AudioRecorderCapabilities.unavailable(
        'Recording sound is not supported on this platform.',
      );
    }
    final List<String> missing = await _host.missingPrograms(platform);
    if (missing.contains('parecord')) {
      return const AudioRecorderCapabilities.unavailable(
        'Recording sound needs the program parecord, which is not installed '
        '(it comes with PulseAudio\'s utilities, pulseaudio-utils).',
        requirements: [
          'parecord, from pulseaudio-utils, for every recording',
          'ffmpeg, for AAC, Opus and FLAC',
        ],
      );
    }
    final bool allowed = await _mayRecord();
    _check(cancel, 'capabilities');
    if (allowed && (await devices(cancel: cancel)).isEmpty) {
      return const AudioRecorderCapabilities.unavailable(
        'There is no microphone.',
        code: MediaErrorCode.noDevice,
      );
    }
    final List<String> requirements = [
      if (missing.contains('ffmpeg')) 'ffmpeg, for AAC, Opus and FLAC',
    ];
    final List<AudioFileFormat> formats = [];
    for (final AudioFileFormat format in [
      ...platform.compressedCandidates,
      AudioFileFormat.wav,
    ]) {
      _check(cancel, 'capabilities');
      if (_failed.contains(format) ||
          (format != AudioFileFormat.wav && missing.contains('ffmpeg'))) {
        continue;
      }
      // A take running on this recorder is not interrupted to test formats.
      if (allowed && _session == null) {
        if (await _startsOnce(format)) formats.add(format);
      } else if (format == AudioFileFormat.wav || await _claims(format)) {
        formats.add(format);
      }
    }
    if (formats.isEmpty) {
      return AudioRecorderCapabilities.unavailable(
        'No sound format starts recording here.',
        code: MediaErrorCode.unsupported,
        requirements: requirements,
      );
    }
    final AudioRecorderCapabilities result =
        AudioRecorderCapabilities.available(
          formats: formats,
          requirements: requirements,
        );
    if (allowed && _session == null) _capabilities = result;
    return result;
  }

  Future<bool> _claims(AudioFileFormat format) async {
    try {
      return await _backend.isEncoderSupported(_encoderOf(format));
    } on Object {
      return false;
    }
  }

  /// Starts [format] for an instant and throws the take away.
  Future<bool> _startsOnce(AudioFileFormat format) async {
    if (_verified.contains(format)) return true;
    if (format != AudioFileFormat.wav && !await _claims(format)) return false;
    try {
      if (format == AudioFileFormat.wav) {
        final Stream<Uint8List> stream = await _backend.startStream(
          const RecordConfig(encoder: AudioEncoder.pcm16bits, numChannels: 1),
        );
        final StreamSubscription<Uint8List> drain = stream.listen((_) {});
        await _backend.cancel();
        await drain.cancel();
      } else {
        final String? path = await _host.newRecordingPath(format);
        await _backend.start(
          RecordConfig(encoder: _encoderOf(format), numChannels: 1),
          path: path ?? '',
        );
        await _backend.cancel();
        if (path != null) await _host.delete(path);
      }
      _verified.add(format);
      return true;
    } on Object {
      _failed.add(format);
      try {
        await _backend.cancel();
      } on Object {
        // Nothing was running.
      }
      return false;
    }
  }

  @override
  Future<AudioRecordingSession> start(
    AudioRecordingSettings settings, {
    TomCancellationToken cancel = TomCancellationToken.none,
  }) async {
    _check(cancel, 'start');
    if (_session != null) {
      throw const MediaFailed(
        'A recording is already running on this recorder.',
      );
    }
    final AudioRecorderCapabilities can = await capabilities(cancel: cancel);
    can.ensure();
    if (!await _mayRecord()) {
      throw const MediaPermissionRefused(
        'Recording sound is not allowed: the microphone permission has not '
        'been given.',
      );
    }
    final AudioFileFormat format = settings.format;
    if (!can.formats.contains(format)) {
      throw MediaUnsupported(
        '${format.name} cannot be recorded here; offered are '
        '${can.formats.map((f) => f.name).join(', ')}.',
      );
    }
    final MediaDevice? device = settings.device;
    if (device != null &&
        !(await devices(cancel: cancel)).any((d) => d.id == device.id)) {
      throw MediaNoDevice('The microphone "${device.label}" is not there.');
    }
    _check(cancel, 'start');
    final RecordConfig config = RecordConfig(
      encoder: format == AudioFileFormat.wav
          ? AudioEncoder.pcm16bits
          : _encoderOf(format),
      bitRate: settings.bitRate ?? 128000,
      sampleRate: settings.sampleRate,
      numChannels: settings.channels,
      device: device == null
          ? null
          : InputDevice(id: device.id, label: device.label),
    );
    final _RecordSession session = _RecordSession(
      backend: _backend,
      host: _host,
      settings: settings,
      config: config,
      levelInterval: levelInterval,
      onEnd: () => _session = null,
    );
    try {
      await session.begin();
    } on Object catch (error) {
      throw _mapError(error, 'The recording did not start.');
    }
    _session = session;
    return session;
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    final _RecordSession? open = _session;
    if (open != null) await open.cancel();
    _disposed = true;
    await _backend.dispose();
  }
}

AudioEncoder _encoderOf(AudioFileFormat format) => switch (format) {
  AudioFileFormat.aacLc => AudioEncoder.aacLc,
  AudioFileFormat.opus => AudioEncoder.opus,
  AudioFileFormat.flac => AudioEncoder.flac,
  AudioFileFormat.wav => AudioEncoder.wav,
};

String _detailOf(Object error) =>
    error is PlatformException ? (error.message ?? error.code) : '$error';

/// The typed error for what the platform threw.
MediaException _mapError(Object error, String what) {
  if (error is MediaException) return error;
  final String detail = _detailOf(error);
  final String lower = detail.toLowerCase();
  // Linux records through programs: one that could not be started is
  // missing; one that ran and found no sound server is not.
  if (_soundServerAbsent(lower)) {
    return MediaUnavailable(
      '$what No PulseAudio sound server answers (PipeWire\'s PulseAudio '
      'server counts): it runs in a desktop session, not over SSH alone.',
      detail: detail,
    );
  }
  if (_programMissing(lower)) {
    if (lower.contains('ffmpeg')) {
      return MediaUnavailable(
        '$what It needs the program ffmpeg, which is not installed.',
        detail: detail,
      );
    }
    if (lower.contains('parecord') || lower.contains('pactl')) {
      return MediaUnavailable(
        '$what It needs the program parecord (pulseaudio-utils), which is '
        'not installed.',
        detail: detail,
      );
    }
  }
  if (lower.contains('permission') ||
      lower.contains('denied') ||
      lower.contains('notallowed')) {
    return MediaPermissionRefused(
      '$what The microphone permission was refused.',
      detail: detail,
    );
  }
  if (error is RecordResumeNoDeviceException ||
      lower.contains('no_input_device') ||
      lower.contains('notfound') ||
      lower.contains('no input device')) {
    return MediaNoDevice('$what There is no microphone.', detail: detail);
  }
  return MediaFailed(what, detail: detail);
}

/// Whether a program could not be started at all: not on the path.
bool _programMissing(String lower) =>
    lower.contains('no such file or directory') ||
    lower.contains('cannot run') ||
    lower.contains('command not found') ||
    lower.contains('errno = 2');

/// Whether PulseAudio's tools ran and found no server to talk to.
bool _soundServerAbsent(String lower) =>
    lower.contains('pa_context_connect') ||
    (lower.contains('connection refused') &&
        (lower.contains('pactl') || lower.contains('parecord')));

RecordingEnd _endOf(RecordStop stop) {
  final String? message = stop.error;
  return switch (stop.reason) {
    RecordStopReason.routeChange => RecordingEnd(
      RecordingEndReason.deviceLost,
      message ?? 'The microphone went away.',
    ),
    RecordStopReason.interruption => RecordingEnd(
      RecordingEndReason.interrupted,
      message ?? 'The system took the microphone.',
    ),
    RecordStopReason.error =>
      (message ?? '').toLowerCase().contains('permission')
          ? RecordingEnd(RecordingEndReason.permissionRevoked, message)
          : RecordingEnd(RecordingEndReason.failed, message),
    RecordStopReason.stop => RecordingEnd(
      RecordingEndReason.failed,
      message ?? 'The platform ended the recording.',
    ),
  };
}

/// One take. A WAV is written here from the raw samples; the other formats
/// are written by the platform.
final class _RecordSession implements AudioRecordingSession {
  _RecordSession({
    required RecordBackend backend,
    required RecordHost host,
    required this.settings,
    required RecordConfig config,
    required this.levelInterval,
    required void Function() onEnd,
  }) : _backend = backend,
       _host = host,
       _config = config,
       _onEnd = onEnd,
       _framer = Pcm16Framer(
         PcmFormat(
           sampleRate: settings.sampleRate,
           channels: settings.channels,
         ),
       );

  final RecordBackend _backend;
  final RecordHost _host;
  final AudioRecordingSettings settings;
  final Duration levelInterval;
  final void Function() _onEnd;

  /// The configuration as the platform adjusted it last.
  RecordConfig _config;
  final Pcm16Framer _framer;

  final StreamController<AudioLevel> _levels = StreamController.broadcast();
  final StreamController<AudioChunk> _samples = StreamController.broadcast();
  final Completer<RecordingEnd> _ended = Completer<RecordingEnd>();
  final Stopwatch _clock = Stopwatch();
  final List<StreamSubscription<Object?>> _subscriptions = [];

  bool get _ownWav => settings.format == AudioFileFormat.wav;

  String? _path;
  WavSink? _wav;
  Completer<void>? _streamDone;
  double _peak = AudioLevel.floorDbfs;
  Duration _lastLevel = Duration.zero;

  /// Set while this session itself stops or cancels the take, so the
  /// platform's report of the end is not taken for the system's.
  bool _ending = false;

  /// What a session the system ended kept; null when nothing was.
  Future<MediaRecording?>? _kept;

  @override
  RecordingState state = RecordingState.recording;

  @override
  Duration get elapsed => _clock.elapsed;

  @override
  Stream<AudioLevel> get levels => _levels.stream;

  @override
  Stream<AudioChunk> get samples => _samples.stream;

  @override
  Future<RecordingEnd> get ended => _ended.future;

  Future<void> begin() async {
    await _backend.setOnConfigChanged((RecordConfig adjusted) {
      _config = adjusted;
      _framer.format = PcmFormat(
        sampleRate: adjusted.sampleRate,
        channels: adjusted.numChannels,
      );
    });
    _subscriptions
      ..add(_backend.onStateChanged().listen(_onState))
      ..add(_backend.onStopped().listen(_onStopped));
    try {
      if (_ownWav) {
        final String? path = await _host.newRecordingPath(AudioFileFormat.wav);
        _path = path;
        _wav = await _host.openWav(path);
        final Stream<Uint8List> stream = await _backend.startStream(_config);
        final Completer<void> done = Completer<void>();
        _streamDone = done;
        _subscriptions.add(
          stream.listen(
            _onBytes,
            onDone: done.complete,
            onError: (_) {
              if (!done.isCompleted) done.complete();
            },
          ),
        );
      } else {
        final String? path = await _host.newRecordingPath(settings.format);
        _path = path;
        await _backend.start(_config, path: path ?? '');
        _subscriptions.add(
          _backend.onAmplitudeChanged(levelInterval).listen((Amplitude a) {
            if (state != RecordingState.recording) return;
            final double dbfs = a.current.isFinite
                ? a.current.clamp(AudioLevel.floorDbfs, 0.0)
                : AudioLevel.floorDbfs;
            _levels.add(AudioLevel(dbfs: dbfs, at: elapsed));
          }),
        );
      }
    } on Object {
      await _release();
      await _wav?.discard();
      rethrow;
    }
    _clock.start();
  }

  void _onBytes(Uint8List bytes) {
    _wav?.add(bytes);
    final AudioChunk? chunk = _framer.add(bytes);
    if (chunk == null) return;
    _samples.add(chunk);
    final double peak = peakDbfs(chunk);
    if (peak > _peak) _peak = peak;
    if (_framer.duration - _lastLevel >= levelInterval) {
      _lastLevel = _framer.duration;
      _levels.add(AudioLevel(dbfs: _peak, at: elapsed));
      _peak = AudioLevel.floorDbfs;
    }
  }

  void _onState(RecordState platformState) {
    if (state == RecordingState.stopped) return;
    switch (platformState) {
      case RecordState.record:
        state = RecordingState.recording;
        _clock.start();
      case RecordState.pause:
        state = RecordingState.paused;
        _clock.stop();
      case RecordState.stop:
        break;
    }
  }

  void _onStopped(RecordStop stop) {
    if (_ending || _ended.isCompleted) return;
    // The platform ended the take: keep what it wrote.
    final RecordingEnd end = _endOf(stop);
    final Future<MediaRecording?> kept = _keep(stop.path);
    _kept = kept;
    unawaited(kept.then((_) => _finish(end)));
  }

  Future<MediaRecording?> _keep(String? platformPath) async {
    try {
      if (_ownWav) {
        await _streamDone?.future.timeout(
          const Duration(seconds: 2),
          onTimeout: () {},
        );
        if (_framer.frames == 0) return null;
        return await _describe(await _wav!.close(_framer.format));
      }
      final String? location = platformPath ?? _path;
      if (location == null) return null;
      return await _describe(_sourceOf(location));
    } on Object {
      return null;
    }
  }

  void _mustBeRunning() {
    if (state == RecordingState.stopped) {
      throw const MediaFailed('The recording has ended.');
    }
  }

  @override
  Future<void> pause() async {
    _mustBeRunning();
    try {
      await _backend.pause();
    } on Object catch (error) {
      throw _mapError(error, 'The recording could not be paused.');
    }
    state = RecordingState.paused;
    _clock.stop();
  }

  @override
  Future<void> resume() async {
    _mustBeRunning();
    try {
      await _backend.resume();
    } on Object catch (error) {
      throw _mapError(error, 'The recording could not go on.');
    }
    state = RecordingState.recording;
    _clock.start();
  }

  @override
  Future<MediaRecording> stop() async {
    final Future<MediaRecording?>? kept = _kept;
    if (kept != null) {
      final MediaRecording? recording = await kept;
      if (recording == null) {
        throw MediaFailed(
          'Nothing was kept of the recording: ${await _ended.future}.',
        );
      }
      return recording;
    }
    _mustBeRunning();
    _ending = true;
    final String? location;
    try {
      location = await _backend.stop();
    } on Object catch (error) {
      await _finish(const RecordingEnd(RecordingEndReason.failed));
      throw _mapError(error, 'The recording could not be stopped.');
    }
    final MediaRecording recording;
    try {
      if (_ownWav) {
        // The stream ends once the platform has handed over the last bytes.
        await _streamDone?.future.timeout(
          const Duration(seconds: 5),
          onTimeout: () {},
        );
        recording = await _describe(await _wav!.close(_framer.format));
      } else {
        final String? at = location ?? _path;
        if (at == null || at.isEmpty) {
          throw const MediaFailed('The platform gave no recording.');
        }
        recording = await _describe(_sourceOf(at));
      }
    } finally {
      await _finish(const RecordingEnd(RecordingEndReason.stopped));
    }
    return recording;
  }

  @override
  Future<void> cancel() async {
    if (state == RecordingState.stopped) return;
    _ending = true;
    try {
      await _backend.cancel();
    } on Object {
      // The take is thrown away whatever the platform says.
    }
    await _wav?.discard();
    await _finish(const RecordingEnd(RecordingEndReason.cancelled));
  }

  MediaSource _sourceOf(String location) =>
      location.startsWith('blob:') || location.startsWith('http')
      ? MediaSource.url(Uri.parse(location), mimeType: settings.format.mimeType)
      : MediaSource.file(location);

  /// The recording as its header says it is.
  Future<MediaRecording> _describe(MediaSource source) async {
    final MediaByteReader? reader = switch (source) {
      MediaBytesSource(:final Uint8List bytes) => MemoryMediaByteReader(bytes),
      MediaFileSource(:final String path) => await _host.reader(path),
      MediaUrlSource(:final Uri uri) => await _host.reader('$uri'),
    };
    final MediaHeaderFacts? facts = reader == null
        ? null
        : await readMediaHeader(reader);
    final String mimeType =
        facts?.mimeType ??
        (settings.format == AudioFileFormat.opus && source is MediaUrlSource
            ? 'audio/webm'
            : settings.format.mimeType);
    return MediaRecording(
      source: switch (source) {
        MediaUrlSource(:final Uri uri) => MediaSource.url(
          uri,
          mimeType: mimeType,
        ),
        _ => source,
      },
      duration: facts?.duration ?? elapsed,
      mimeType: mimeType,
      sizeBytes: reader?.length,
      sampleRate: facts?.sampleRate ?? _config.sampleRate,
      channels: facts?.channels ?? _config.numChannels,
    );
  }

  Future<void> _release() async {
    for (final StreamSubscription<Object?> subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    _subscriptions.clear();
    await _backend.setOnConfigChanged(null);
  }

  Future<void> _finish(RecordingEnd end) async {
    if (_ended.isCompleted) return;
    state = RecordingState.stopped;
    _clock.stop();
    _ended.complete(end);
    _onEnd();
    await _release();
    await _levels.close();
    await _samples.close();
  }
}
