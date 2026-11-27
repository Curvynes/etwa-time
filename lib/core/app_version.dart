/// Single source of truth for application version metadata displayed in Settings and JSON exports.
abstract final class AppVersion {
  static const String versionName = '1.0.0-beta.3';
  static const int buildNumber = 3;
  static const String displayVersion = '$versionName ($buildNumber)';
}
