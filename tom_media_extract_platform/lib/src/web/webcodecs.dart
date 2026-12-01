/// The part of WebCodecs' audio decoding the browser's half uses;
/// `package:web` binds WebCodecs' video classes but not these.
library;

import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// Whether this browser has WebCodecs' `AudioDecoder`.
bool get hasAudioDecoder => globalContext.has('AudioDecoder');

@JS('AudioDecoder')
extension type AudioDecoder._(JSObject _) implements JSObject {
  external factory AudioDecoder(AudioDecoderInit init);

  external static JSPromise<AudioDecoderSupport> isConfigSupported(
    AudioDecoderConfig config,
  );

  external void configure(AudioDecoderConfig config);
  external void decode(EncodedAudioChunk chunk);
  external JSPromise<JSAny?> flush();
  external void close();
  external String get state;
  external int get decodeQueueSize;
}

extension type AudioDecoderInit._(JSObject _) implements JSObject {
  external factory AudioDecoderInit({
    required JSFunction output,
    required JSFunction error,
  });
}

extension type AudioDecoderConfig._(JSObject _) implements JSObject {
  external factory AudioDecoderConfig({
    required String codec,
    required int sampleRate,
    required int numberOfChannels,
    JSUint8Array? description,
  });
}

extension type AudioDecoderSupport._(JSObject _) implements JSObject {
  external bool get supported;
}

@JS('EncodedAudioChunk')
extension type EncodedAudioChunk._(JSObject _) implements JSObject {
  external factory EncodedAudioChunk(EncodedAudioChunkInit init);
}

extension type EncodedAudioChunkInit._(JSObject _) implements JSObject {
  external factory EncodedAudioChunkInit({
    required String type,
    required int timestamp,
    required JSUint8Array data,
  });
}

extension type AudioData._(JSObject _) implements JSObject {
  external int get sampleRate;
  external int get numberOfFrames;
  external int get numberOfChannels;

  /// Microseconds from the start of the media, as the chunk was given.
  external int get timestamp;

  external void copyTo(
    JSFloat32Array destination,
    AudioDataCopyToOptions options,
  );
  external void close();
}

extension type AudioDataCopyToOptions._(JSObject _) implements JSObject {
  external factory AudioDataCopyToOptions({
    required int planeIndex,
    String format,
  });
}

/// The browser's memory in use by scripts, where it tells (Chrome); null
/// elsewhere.
int? get usedJsHeapSize {
  final JSObject performance = globalContext.getProperty('performance'.toJS);
  if (!performance.has('memory')) return null;
  final JSObject memory = performance.getProperty('memory'.toJS);
  return (memory.getProperty('usedJSHeapSize'.toJS) as JSNumber).toDartInt;
}
