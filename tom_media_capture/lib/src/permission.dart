/// The state of a permission to record.
library;

/// Where the permission for a microphone or a camera stands.
enum MediaPermissionState {
  /// Recording is allowed.
  granted,

  /// Not asked yet: asking shows the system's dialog.
  notDetermined,

  /// Refused; asking again may show the dialog again.
  denied,

  /// Refused for good, or forbidden by a policy: only the system's settings
  /// change it.
  permanentlyDenied,

  /// The platform has no such permission (a desktop program on Windows or
  /// Linux is not asked).
  notApplicable;

  /// Whether recording may start.
  bool get allowsRecording => this == granted || this == notApplicable;
}
