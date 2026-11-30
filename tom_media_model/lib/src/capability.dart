/// Whether a capability is there, asked before anything is started.
library;

import 'errors.dart';
import 'json.dart';

/// Whether an implementation can do what it is for on this platform, in this
/// installation, right now; and when it cannot, why.
///
/// Every implementation of a media interface answers `capabilities()` with
/// one of these (or a subclass that adds what it offers). An application
/// asks first and shows [reason]; a call made anyway fails with the error
/// [ensure] throws.
class MediaCapability {
  /// The capability is there.
  const MediaCapability.available()
    : available = true,
      code = null,
      reason = null;

  /// The capability is not there: [code] says of which kind the obstacle is,
  /// [reason] says it in words.
  const MediaCapability.unavailable(
    String this.reason, {
    MediaErrorCode this.code = MediaErrorCode.unavailable,
  }) : available = false;

  /// Reads the JSON form written by [toJson].
  factory MediaCapability.fromJson(JsonMap json) =>
      jsonRequired<bool>(json, 'available')
      ? const MediaCapability.available()
      : MediaCapability.unavailable(
          jsonRequired<String>(json, 'reason'),
          code: enumFromJson(MediaErrorCode.values, json, 'code'),
        );

  /// Whether the capability can be used.
  final bool available;

  /// The kind of obstacle; null when [available].
  final MediaErrorCode? code;

  /// The obstacle in words for a user; null when [available].
  final String? reason;

  /// Throws the typed error for this obstacle; does nothing when [available].
  void ensure() {
    final MediaException? error = toException();
    if (error != null) {
      throw error;
    }
  }

  /// The typed error for this obstacle, or null when [available].
  MediaException? toException() {
    if (available) {
      return null;
    }
    final String message = reason!;
    return switch (code!) {
      MediaErrorCode.permissionRefused => MediaPermissionRefused(message),
      MediaErrorCode.noDevice => MediaNoDevice(message),
      MediaErrorCode.unsupported => MediaUnsupported(message),
      MediaErrorCode.unavailable => MediaUnavailable(message),
      MediaErrorCode.failed => MediaFailed(message),
    };
  }

  JsonMap toJson() => {
    'available': available,
    if (code != null) 'code': code!.name,
    if (reason != null) 'reason': reason,
  };

  @override
  bool operator ==(Object other) =>
      other is MediaCapability &&
      other.runtimeType == runtimeType &&
      other.available == available &&
      other.code == code &&
      other.reason == reason;

  @override
  int get hashCode => Object.hash(available, code, reason);

  @override
  String toString() =>
      available ? 'available' : 'unavailable (${code!.name}): $reason';
}
