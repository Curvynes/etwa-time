/// Single source of truth for application version metadata displayed in Settings and JSON exports.
abstract final class AppVersion {
  static const String appName = 'Etwa Time';
  static const String versionName = '1.0.0-beta.13';
  static const int buildNumber = 13;
  static const String displayVersion = '$versionName ($buildNumber)';
  static const String privacyPolicyUrl =
      'https://curvynes.github.io/etwa-time/privacy.html';

  /// Optional `--dart-define=ETWA_GITHUB_REPO=owner/repo` baked into CI/release builds
  /// so the in-app updater automatically checks GitHub Releases for new APKs.
  static const String defaultGithubRepo = String.fromEnvironment(
    'ETWA_GITHUB_REPO',
    defaultValue: 'Curvynes/etwa-time',
  );

  /// Optional `--dart-define=ETWA_UPDATE_MANIFEST_URL=https://.../latest.json`
  /// for self-hosted release manifests.
  static const String defaultUpdateManifestUrl = String.fromEnvironment(
    'ETWA_UPDATE_MANIFEST_URL',
    defaultValue: '',
  );
}
