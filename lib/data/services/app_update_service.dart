import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../../core/core.dart';
import 'native_system_bridge.dart';

/// Metadata for a newer APK release discovered via GitHub Releases or `latest.json`.
class AppUpdateRelease {
  const AppUpdateRelease({
    required this.version,
    this.buildNumber,
    required this.apkUrl,
    this.releasePageUrl,
    this.releaseNotes,
    this.sha256,
    this.sizeBytes,
  });

  final String version;
  final int? buildNumber;
  final Uri apkUrl;
  final Uri? releasePageUrl;
  final String? releaseNotes;
  final String? sha256;
  final int? sizeBytes;

  /// Clean bullet lines extracted from GitHub Release notes or manifest `releaseNotes`,
  /// skipping boilerplate SHA-256/install lines and markdown section headings.
  List<String> get changelogLines {
    final raw = releaseNotes?.trim();
    if (raw == null || raw.isEmpty) return const [];

    final lines = <String>[];
    for (final rawLine in raw.split('\n')) {
      var line = rawLine.trim();
      if (line.isEmpty) continue;
      final lower = line.toLowerCase();
      if (lower.startsWith('**etwa time**')) continue;
      if (line.startsWith('#')) continue;

      if (line.startsWith('- ') || line.startsWith('* ') || line.startsWith('• ') || line.startsWith('· ')) {
        line = line.substring(2).trim();
      } else if (line.startsWith('-') || line.startsWith('*') || line.startsWith('•')) {
        line = line.substring(1).trim();
      }
      final cleanedLower = line.toLowerCase();
      if (cleanedLower.startsWith('**sha-256:**') ||
          cleanedLower.startsWith('sha-256:') ||
          cleanedLower.startsWith('**install:**') ||
          cleanedLower.startsWith('install:')) {
        continue;
      }
      if (line.isNotEmpty) {
        lines.add(line);
      }
    }
    return lines;
  }
}

/// Result of launching Android's package installer for a downloaded APK.
enum ApkInstallOutcome {
  launched,
  needsPermission,
  failed,
}

/// Checks GitHub Releases (including beta prereleases) or a self-hosted `latest.json`
/// manifest for newer Android APKs, downloads them with progress and optional SHA-256
/// verification, and hands them off to Android's package installer.
class AppUpdateService {
  AppUpdateService({
    required NativeSystemBridge systemBridge,
    http.Client? client,
    this.enablePlatformChannels = true,
  })  : _systemBridge = systemBridge,
        _client = client ?? http.Client(),
        _ownsClient = client == null;

  final NativeSystemBridge _systemBridge;
  final http.Client _client;
  final bool _ownsClient;
  final bool enablePlatformChannels;

  static final RegExp _sha256Pattern = RegExp(
    r'(?:sha-?256\s*[:=]\s*|\b)([a-f0-9]{64})\b',
    caseSensitive: false,
  );

  void dispose() {
    if (_ownsClient) {
      _client.close();
    }
  }

  /// Extracts a lowercase 64-hex SHA-256 checksum from release notes or manifest text.
  static String? extractSha256FromText(String? text) {
    if (text == null || text.trim().isEmpty) return null;
    final match = _sha256Pattern.firstMatch(text);
    return match?.group(1)?.toLowerCase();
  }

  /// Returns `true` when `candidateVersion` (+ optional `candidateBuildNumber`) is strictly
  /// newer than `currentVersion` (+ `currentBuildNumber`), supporting semver prereleases
  /// such as `1.0.0-beta.9 > 1.0.0-beta.8` and `1.0.0 > 1.0.0-beta.9`.
  static bool isNewerVersion({
    required String candidateVersion,
    int? candidateBuildNumber,
    String currentVersion = AppVersion.versionName,
    int currentBuildNumber = AppVersion.buildNumber,
  }) {
    final cand = _ParsedSemver.parse(candidateVersion, fallbackBuild: candidateBuildNumber);
    final curr = _ParsedSemver.parse(currentVersion, fallbackBuild: currentBuildNumber);
    if (cand == null || curr == null) return false;
    return cand.compareTo(curr) > 0;
  }

  /// Fetches release metadata from `manifestUrl` (if non-empty) or GitHub Releases for
  /// `githubRepo` (`owner/repo`), returning the newest release strictly newer than the
  /// running version or `null` if up to date / unconfigured.
  Future<AppUpdateRelease?> checkForUpdate({
    String? githubRepo,
    String? manifestUrl,
    String currentVersion = AppVersion.versionName,
    int currentBuildNumber = AppVersion.buildNumber,
  }) async {
    final resolvedManifest = (manifestUrl ?? AppVersion.defaultUpdateManifestUrl).trim();
    if (resolvedManifest.isNotEmpty) {
      return _checkManifest(
        Uri.parse(resolvedManifest),
        currentVersion: currentVersion,
        currentBuildNumber: currentBuildNumber,
      );
    }

    final resolvedRepo = (githubRepo ?? AppVersion.defaultGithubRepo).trim();
    if (resolvedRepo.isNotEmpty) {
      return _checkGitHubReleases(
        resolvedRepo,
        currentVersion: currentVersion,
        currentBuildNumber: currentBuildNumber,
      );
    }

    return null;
  }

  Future<AppUpdateRelease?> _checkManifest(
    Uri manifestUri, {
    required String currentVersion,
    required int currentBuildNumber,
  }) async {
    final response = await _client
        .get(
          manifestUri,
          headers: const <String, String>{
            'Accept': 'application/json',
            'User-Agent': 'EtwaTime/${AppVersion.versionName}',
          },
        )
        .timeout(const Duration(seconds: 15));

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw HttpException('Manifest HTTP ${response.statusCode}', uri: manifestUri);
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Invalid update manifest JSON');
    }

    final version = (decoded['version'] as String?)?.trim() ?? '';
    final rawApkUrl = (decoded['apkUrl'] as String?)?.trim() ?? '';
    if (version.isEmpty || rawApkUrl.isEmpty) {
      throw const FormatException('Update manifest missing version or apkUrl');
    }

    final buildVal = decoded['buildNumber'];
    final buildNumber = buildVal is num ? buildVal.toInt() : null;
    if (!isNewerVersion(
      candidateVersion: version,
      candidateBuildNumber: buildNumber,
      currentVersion: currentVersion,
      currentBuildNumber: currentBuildNumber,
    )) {
      return null;
    }

    final apkUri = manifestUri.resolve(rawApkUrl);
    final rawReleasePage = (decoded['releasePageUrl'] as String?)?.trim();
    final rawNotes = (decoded['releaseNotes'] as String?)?.trim();
    final rawSha = (decoded['sha256'] as String?)?.trim();
    final rawSize = decoded['sizeBytes'];

    return AppUpdateRelease(
      version: _stripLeadingV(version),
      buildNumber: buildNumber,
      apkUrl: apkUri,
      releasePageUrl: (rawReleasePage != null && rawReleasePage.isNotEmpty)
          ? manifestUri.resolve(rawReleasePage)
          : null,
      releaseNotes: rawNotes,
      sha256: extractSha256FromText(rawSha),
      sizeBytes: rawSize is num ? rawSize.toInt() : null,
    );
  }

  Future<AppUpdateRelease?> _checkGitHubReleases(
    String repo, {
    required String currentVersion,
    required int currentBuildNumber,
  }) async {
    final uri = Uri.parse('https://api.github.com/repos/$repo/releases?per_page=10');
    final response = await _client
        .get(
          uri,
          headers: const <String, String>{
            'Accept': 'application/vnd.github+json',
            'User-Agent': 'EtwaTime/${AppVersion.versionName}',
          },
        )
        .timeout(const Duration(seconds: 15));

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw HttpException('GitHub Releases HTTP ${response.statusCode}', uri: uri);
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! List<dynamic>) return null;

    AppUpdateRelease? best;
    for (final entry in decoded) {
      if (entry is! Map<String, dynamic>) continue;
      if (entry['draft'] == true) continue;

      final tag = (entry['tag_name'] as String?)?.trim() ?? '';
      if (tag.isEmpty) continue;

      final assets = entry['assets'];
      if (assets is! List<dynamic>) continue;

      Map<String, dynamic>? apkAsset;
      for (final asset in assets) {
        if (asset is! Map<String, dynamic>) continue;
        final name = (asset['name'] as String?)?.toLowerCase() ?? '';
        final downloadUrl = (asset['browser_download_url'] as String?)?.trim() ?? '';
        if (name.endsWith('.apk') && downloadUrl.isNotEmpty) {
          apkAsset = asset;
          break;
        }
      }
      if (apkAsset == null) continue;

      if (!isNewerVersion(
        candidateVersion: tag,
        currentVersion: currentVersion,
        currentBuildNumber: currentBuildNumber,
      )) {
        continue;
      }

      final body = entry['body'] as String?;
      final htmlUrl = (entry['html_url'] as String?)?.trim();
      final sizeVal = apkAsset['size'];
      final release = AppUpdateRelease(
        version: _stripLeadingV(tag),
        apkUrl: Uri.parse(apkAsset['browser_download_url'] as String),
        releasePageUrl: (htmlUrl != null && htmlUrl.isNotEmpty)
            ? Uri.tryParse(htmlUrl)
            : null,
        releaseNotes: body?.trim(),
        sha256: extractSha256FromText(body),
        sizeBytes: sizeVal is num ? sizeVal.toInt() : null,
      );

      if (best == null ||
          isNewerVersion(
            candidateVersion: release.version,
            candidateBuildNumber: release.buildNumber,
            currentVersion: best.version,
            currentBuildNumber: best.buildNumber ?? 0,
          )) {
        best = release;
      }
    }

    return best;
  }

  /// Downloads the APK for `release`, optionally verifies its SHA-256 digest, and launches
  /// the native Android package installer.
  Future<ApkInstallOutcome> downloadAndInstall(
    AppUpdateRelease release, {
    void Function(double progress)? onProgress,
    Directory? downloadDir,
  }) async {
    final targetDir = downloadDir ??
        (enablePlatformChannels
            ? await getTemporaryDirectory()
            : Directory.systemTemp);
    if (!targetDir.existsSync()) {
      targetDir.createSync(recursive: true);
    }

    final apkFile = File(
      '${targetDir.path}${Platform.pathSeparator}etwa-time-update.apk',
    );
    try {
      if (apkFile.existsSync()) {
        apkFile.deleteSync();
      }
    } on FileSystemException { /* Ignore ENOENT / concurrent deletion. */ }

    final request = http.Request('GET', release.apkUrl)
      ..headers['User-Agent'] = 'EtwaTime/${AppVersion.versionName}';
    final streamed = await _client.send(request).timeout(const Duration(seconds: 60));
    if (streamed.statusCode < 200 || streamed.statusCode >= 300) {
      throw HttpException(
        'APK download failed with HTTP ${streamed.statusCode}',
        uri: release.apkUrl,
      );
    }

    final totalBytes = streamed.contentLength ?? release.sizeBytes ?? 0;
    final bytes = <int>[];
    var received = 0;

    final sink = apkFile.openWrite();
    try {
      await for (final chunk in streamed.stream) {
        sink.add(chunk);
        bytes.addAll(chunk);
        received += chunk.length;
        if (onProgress != null && totalBytes > 0) {
          onProgress((received / totalBytes).clamp(0.0, 1.0));
        }
      }
      await sink.flush();
    } finally {
      await sink.close();
    }

    final expectedSha = release.sha256?.trim().toLowerCase();
    if (expectedSha != null && expectedSha.isNotEmpty) {
      final actualSha = sha256.convert(bytes).toString().toLowerCase();
      if (actualSha != expectedSha) {
        try {
          if (apkFile.existsSync()) {
            apkFile.deleteSync();
          }
        } on FileSystemException { /* Ignore ENOENT / concurrent deletion. */ }
        throw StateError(
          'APK SHA-256 mismatch (expected $expectedSha, got $actualSha)',
        );
      }
    }

    onProgress?.call(1.0);

    final status = await _systemBridge.installApk(apkFile.path);
    switch (status) {
      case 'launched':
        return ApkInstallOutcome.launched;
      case 'needs_permission':
        return ApkInstallOutcome.needsPermission;
      default:
        return ApkInstallOutcome.failed;
    }
  }

  static String _stripLeadingV(String version) {
    final trimmed = version.trim();
    if (trimmed.startsWith('v') || trimmed.startsWith('V')) {
      return trimmed.substring(1);
    }
    return trimmed;
  }
}

class _ParsedSemver implements Comparable<_ParsedSemver> {
  const _ParsedSemver({
    required this.major,
    required this.minor,
    required this.patch,
    required this.prereleaseParts,
    this.buildNumber = 0,
  });

  final int major;
  final int minor;
  final int patch;
  final List<String> prereleaseParts;
  final int buildNumber;

  static _ParsedSemver? parse(String raw, {int? fallbackBuild}) {
    var cleaned = raw.trim();
    if (cleaned.isEmpty) return null;
    if (cleaned.startsWith('v') || cleaned.startsWith('V')) {
      cleaned = cleaned.substring(1);
    }

    var build = fallbackBuild ?? 0;
    final plusIdx = cleaned.indexOf('+');
    if (plusIdx >= 0) {
      final buildStr = cleaned.substring(plusIdx + 1).trim();
      build = int.tryParse(buildStr) ?? build;
      cleaned = cleaned.substring(0, plusIdx);
    }

    var preParts = const <String>[];
    final dashIdx = cleaned.indexOf('-');
    if (dashIdx >= 0) {
      final preStr = cleaned.substring(dashIdx + 1).trim();
      if (preStr.isNotEmpty) {
        preParts = preStr.split('.');
      }
      cleaned = cleaned.substring(0, dashIdx);
    }

    final core = cleaned.split('.');
    if (core.isEmpty) return null;
    final major = int.tryParse(core[0]);
    if (major == null) return null;
    final minor = core.length > 1 ? int.tryParse(core[1]) ?? 0 : 0;
    final patch = core.length > 2 ? int.tryParse(core[2]) ?? 0 : 0;

    return _ParsedSemver(
      major: major,
      minor: minor,
      patch: patch,
      prereleaseParts: preParts,
      buildNumber: build,
    );
  }

  @override
  int compareTo(_ParsedSemver other) {
    if (major != other.major) return major.compareTo(other.major);
    if (minor != other.minor) return minor.compareTo(other.minor);
    if (patch != other.patch) return patch.compareTo(other.patch);

    // Stable release (no prerelease) is higher than any prerelease of same x.y.z
    if (prereleaseParts.isEmpty && other.prereleaseParts.isNotEmpty) return 1;
    if (prereleaseParts.isNotEmpty && other.prereleaseParts.isEmpty) return -1;

    final maxLen = prereleaseParts.length > other.prereleaseParts.length
        ? prereleaseParts.length
        : other.prereleaseParts.length;
    for (var i = 0; i < maxLen; i++) {
      if (i >= prereleaseParts.length) return -1;
      if (i >= other.prereleaseParts.length) return 1;
      final a = prereleaseParts[i];
      final b = other.prereleaseParts[i];
      final aInt = int.tryParse(a);
      final bInt = int.tryParse(b);
      if (aInt != null && bInt != null) {
        if (aInt != bInt) return aInt.compareTo(bInt);
      } else if (aInt != null) {
        return -1;
      } else if (bInt != null) {
        return 1;
      } else {
        final cmp = a.compareTo(b);
        if (cmp != 0) return cmp;
      }
    }

    return buildNumber.compareTo(other.buildNumber);
  }
}
