/// Where the demo opens and saves: the place and its details, kept on the
/// device (the token is not here: it is in the platform's secret store).
library;

/// The kind of place.
enum StorageKind {
  /// A GitHub repository, on every platform.
  github,

  /// A folder on this device, picked with the platform's dialog: desktop
  /// only.
  folder,
}

/// The repository the demo saves into unless another is named: the Tom
/// Secrets Manager's demo repository (AV-12, decided for `audiovideo21`).
const String defaultDemoRepository = 'al-the-bear/tom_tsm_demo_vault';

/// The folder every save goes under, in the repository and in a picked
/// folder alike: `tom_media_demo/<device>/<date>/`.
const String demoStorageFolder = 'tom_media_demo';

final class StorageSettings {
  const StorageSettings({
    this.kind = StorageKind.github,
    this.repository = defaultDemoRepository,
    this.folder,
  });

  factory StorageSettings.fromJson(Map<String, Object?> json) =>
      StorageSettings(
        kind:
            StorageKind.values
                .where((StorageKind k) => k.name == json['kind'])
                .firstOrNull ??
            StorageKind.github,
        repository: (json['repository'] as String?) ?? defaultDemoRepository,
        folder: json['folder'] as String?,
      );

  final StorageKind kind;

  /// `owner/name`.
  final String repository;

  /// The picked folder's path, or null before one is picked.
  final String? folder;

  /// Whether [repository] reads as `owner/name`.
  bool get repositoryValid =>
      RegExp(r'^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$').hasMatch(repository);

  StorageSettings copyWith({
    StorageKind? kind,
    String? repository,
    String? folder,
  }) => StorageSettings(
    kind: kind ?? this.kind,
    repository: repository ?? this.repository,
    folder: folder ?? this.folder,
  );

  Map<String, Object?> toJson() => {
    'kind': kind.name,
    'repository': repository,
    'folder': ?folder,
  };
}
