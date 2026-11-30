/// The typed errors of the media packages.
library;

import 'json.dart';

/// Why a media operation did not happen. The same codes say why a capability
/// is unavailable ([MediaCapability]).
enum MediaErrorCode {
  /// The user, or the system for the user, refused the microphone, the
  /// camera or speech recognition.
  permissionRefused,

  /// No microphone, no camera, or the device named is gone.
  noDevice,

  /// The platform cannot read this file, or has no decoder or encoder for
  /// this codec or format.
  unsupported,

  /// The capability does not exist on this platform, or something it needs is
  /// not installed.
  unavailable,

  /// The operation started and the platform reported a failure.
  failed,
}

/// A media operation that did not happen, with its reason in words.
///
/// Sealed: a `switch` over an error is exhaustive. [detail] carries the
/// platform's own reason where it gave one (a GStreamer sentence, an
/// AVFoundation error), unchanged.
sealed class MediaException implements Exception {
  const MediaException(this.message, {this.detail});

  /// Reads the JSON form written by [toJson].
  factory MediaException.fromJson(JsonMap json) {
    final String message = jsonRequired<String>(json, 'message');
    final String? detail = jsonOptional<String>(json, 'detail');
    return switch (enumFromJson(MediaErrorCode.values, json, 'code')) {
      MediaErrorCode.permissionRefused => MediaPermissionRefused(
        message,
        detail: detail,
      ),
      MediaErrorCode.noDevice => MediaNoDevice(message, detail: detail),
      MediaErrorCode.unsupported => MediaUnsupported(message, detail: detail),
      MediaErrorCode.unavailable => MediaUnavailable(message, detail: detail),
      MediaErrorCode.failed => MediaFailed(message, detail: detail),
    };
  }

  /// What did not happen and why, in words for a user.
  final String message;

  /// The platform's own reason, where it gave one.
  final String? detail;

  /// The kind of error.
  MediaErrorCode get code;

  JsonMap toJson() => {
    'code': code.name,
    'message': message,
    if (detail != null) 'detail': detail,
  };

  @override
  bool operator ==(Object other) =>
      other is MediaException &&
      other.code == code &&
      other.message == message &&
      other.detail == detail;

  @override
  int get hashCode => Object.hash(code, message, detail);

  @override
  String toString() =>
      '$runtimeType: $message${detail == null ? '' : ' ($detail)'}';
}

/// Permission for the microphone, the camera or speech recognition was
/// refused or withdrawn.
final class MediaPermissionRefused extends MediaException {
  const MediaPermissionRefused(super.message, {super.detail});

  @override
  MediaErrorCode get code => MediaErrorCode.permissionRefused;
}

/// There is no such device: no microphone, no camera, or the one named is
/// gone.
final class MediaNoDevice extends MediaException {
  const MediaNoDevice(super.message, {super.detail});

  @override
  MediaErrorCode get code => MediaErrorCode.noDevice;
}

/// The platform cannot read this file or has no codec for it.
final class MediaUnsupported extends MediaException {
  const MediaUnsupported(super.message, {super.detail});

  @override
  MediaErrorCode get code => MediaErrorCode.unsupported;
}

/// The capability is not available on this platform or in this installation.
final class MediaUnavailable extends MediaException {
  const MediaUnavailable(super.message, {super.detail});

  @override
  MediaErrorCode get code => MediaErrorCode.unavailable;
}

/// The operation started and failed.
final class MediaFailed extends MediaException {
  const MediaFailed(super.message, {super.detail});

  @override
  MediaErrorCode get code => MediaErrorCode.failed;
}
