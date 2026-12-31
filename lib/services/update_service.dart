import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';

class GithubReleaseInfo {
  final String tagName;
  final String version;
  final String htmlUrl;
  final String? name;
  final String? body;
  final String? publishedAt;

  const GithubReleaseInfo({
    required this.tagName,
    required this.version,
    required this.htmlUrl,
    this.name,
    this.body,
    this.publishedAt,
  });

  factory GithubReleaseInfo.fromJson(Map<String, dynamic> json) {
    final tag = (json['tag_name'] as String?)?.trim() ?? '';
    if (tag.isEmpty) {
      throw const FormatException('Release JSON is missing tag_name.');
    }
    final html = (json['html_url'] as String?)?.trim();
    return GithubReleaseInfo(
      tagName: tag,
      version: UpdateService.normalizeVersion(tag),
      htmlUrl: (html != null && html.isNotEmpty)
          ? html
          : UpdateService.releasesPageUrl,
      name: (json['name'] as String?)?.trim(),
      body: (json['body'] as String?)?.trim(),
      publishedAt: (json['published_at'] as String?)?.trim(),
    );
  }
}

enum UpdateCheckStatus {
  upToDate,
  updateAvailable,
  error,
}

class UpdateCheckResult {
  final UpdateCheckStatus status;
  final String currentVersion;
  final GithubReleaseInfo? release;
  final String? errorMessage;
  final DateTime checkedAt;

  const UpdateCheckResult({
    required this.status,
    required this.currentVersion,
    this.release,
    this.errorMessage,
    required this.checkedAt,
  });

  bool get hasUpdate =>
      status == UpdateCheckStatus.updateAvailable && release != null;
}

typedef LatestReleaseFetcher = Future<GithubReleaseInfo?> Function();

class UpdateService {
  static const String githubOwner = 'DarkestDK';
  static const String githubRepo = 'Muraja-ah';
  static const String defaultCurrentVersion = '1.0.1';
  static const String latestReleaseApiUrl =
      'https://api.github.com/repos/$githubOwner/$githubRepo/releases/latest';
  static const String releasesPageUrl =
      'https://github.com/$githubOwner/$githubRepo/releases/latest';

  static const MethodChannel _deviceChannel =
      MethodChannel('murajaah_hifz/device_info');

  /// Strips leading `v`/`V`, whitespace, and build metadata (`+...`).
  static String normalizeVersion(String raw) {
    var cleaned = raw.trim();
    if (cleaned.startsWith('v') || cleaned.startsWith('V')) {
      cleaned = cleaned.substring(1).trim();
    }
    final plusIdx = cleaned.indexOf('+');
    if (plusIdx != -1) {
      cleaned = cleaned.substring(0, plusIdx).trim();
    }
    return cleaned;
  }

  /// Compares two semantic version strings.
  /// Returns > 0 if [a] is newer than [b], < 0 if older, 0 if equal.
  static int compareVersions(String a, String b) {
    final normA = normalizeVersion(a);
    final normB = normalizeVersion(b);

    final partsA = _splitVersion(normA);
    final partsB = _splitVersion(normB);

    final maxLen = partsA.core.length > partsB.core.length
        ? partsA.core.length
        : partsB.core.length;
    for (int i = 0; i < maxLen; i++) {
      final numA = i < partsA.core.length ? partsA.core[i] : 0;
      final numB = i < partsB.core.length ? partsB.core[i] : 0;
      if (numA != numB) return numA.compareTo(numB);
    }

    // Release (no pre-release suffix) is newer than pre-release of same version
    final preA = partsA.preRelease;
    final preB = partsB.preRelease;
    if (preA == null && preB == null) return 0;
    if (preA == null) return 1;
    if (preB == null) return -1;

    final prePartsA = preA.split('.');
    final prePartsB = preB.split('.');
    final maxPre = prePartsA.length > prePartsB.length
        ? prePartsA.length
        : prePartsB.length;
    for (int i = 0; i < maxPre; i++) {
      if (i >= prePartsA.length) return -1;
      if (i >= prePartsB.length) return 1;
      final segA = prePartsA[i];
      final segB = prePartsB[i];
      final intA = int.tryParse(segA);
      final intB = int.tryParse(segB);
      if (intA != null && intB != null) {
        if (intA != intB) return intA.compareTo(intB);
      } else if (intA != null) {
        return -1;
      } else if (intB != null) {
        return 1;
      } else {
        final cmp = segA.compareTo(segB);
        if (cmp != 0) return cmp;
      }
    }
    return 0;
  }

  static bool isNewerVersion({
    required String remoteVersion,
    required String currentVersion,
  }) {
    return compareVersions(remoteVersion, currentVersion) > 0;
  }

  static ({List<int> core, String? preRelease}) _splitVersion(String v) {
    final dashIdx = v.indexOf('-');
    final coreStr = dashIdx == -1 ? v : v.substring(0, dashIdx);
    final pre = dashIdx == -1 ? null : v.substring(dashIdx + 1).trim();
    final core = coreStr
        .split('.')
        .map((p) => int.tryParse(p.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)
        .toList(growable: false);
    return (core: core, preRelease: (pre == null || pre.isEmpty) ? null : pre);
  }

  /// Returns the strictly next Monday at 12:00 AM (00:00:00) in local timezone.
  static DateTime nextMondayMidnight(DateTime now) {
    final local = now.isUtc ? now.toLocal() : now;
    int daysUntilMonday = (DateTime.monday - local.weekday + 7) % 7;
    if (daysUntilMonday == 0) {
      daysUntilMonday = 7;
    }
    return DateTime(local.year, local.month, local.day + daysUntilMonday);
  }

  /// Returns the most recent Monday at 12:00 AM (00:00:00) <= [now] in local timezone.
  static DateTime mostRecentMondayMidnight(DateTime now) {
    final local = now.isUtc ? now.toLocal() : now;
    final daysSinceMonday = (local.weekday - DateTime.monday + 7) % 7;
    return DateTime(local.year, local.month, local.day - daysSinceMonday);
  }

  /// True when the weekly Monday 12:00 AM check has not yet run for the current week.
  static bool isWeeklyCheckDue({
    required DateTime now,
    DateTime? lastCheckedAt,
  }) {
    if (lastCheckedAt == null) return true;
    final localLast = lastCheckedAt.isUtc ? lastCheckedAt.toLocal() : lastCheckedAt;
    final weekBoundary = mostRecentMondayMidnight(now);
    return localLast.isBefore(weekBoundary);
  }

  /// Reads the running app version from native platform metadata, falling back
  /// to [defaultCurrentVersion] on unsupported platforms or tests.
  static Future<String> resolveCurrentVersion() async {
    if (!Platform.isAndroid) {
      return defaultCurrentVersion;
    }
    try {
      final version = await _deviceChannel.invokeMethod<String>('getAppVersion');
      if (version != null && version.trim().isNotEmpty) {
        return normalizeVersion(version);
      }
    } on MissingPluginException {
      // Fallback for non-Android / unit test runners
    } catch (_) {
      // Fallback cleanly
    }
    return defaultCurrentVersion;
  }

  /// Queries GitHub Releases for the latest published release.
  /// Returns `null` if the repository has no published releases yet (HTTP 404).
  static Future<GithubReleaseInfo?> fetchLatestRelease({
    String apiUrl = latestReleaseApiUrl,
    Duration timeout = const Duration(seconds: 10),
  }) async {
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final uri = Uri.parse(apiUrl);
      final req = await client.getUrl(uri).timeout(timeout);
      req.headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
      req.headers.set(HttpHeaders.userAgentHeader, 'Murajaah-Hifz-App');
      final res = await req.close().timeout(timeout);
      final body = await res.transform(utf8.decoder).join().timeout(timeout);

      if (res.statusCode == HttpStatus.notFound) {
        return null;
      }
      if (res.statusCode != HttpStatus.ok) {
        throw HttpException(
          'GitHub returned HTTP ${res.statusCode}.',
          uri: uri,
        );
      }
      final decoded = json.decode(body);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Unexpected GitHub release response.');
      }
      if (decoded['draft'] == true || decoded['prerelease'] == true) {
        return null;
      }
      return GithubReleaseInfo.fromJson(decoded);
    } finally {
      client.close(force: true);
    }
  }

  /// Runs a full update check and classifies the result.
  static Future<UpdateCheckResult> checkForUpdate({
    required DateTime now,
    String? currentVersion,
    LatestReleaseFetcher? fetcher,
  }) async {
    final version = currentVersion ?? await resolveCurrentVersion();
    final runFetch = fetcher ?? fetchLatestRelease;
    try {
      final release = await runFetch();
      if (release == null) {
        return UpdateCheckResult(
          status: UpdateCheckStatus.upToDate,
          currentVersion: version,
          checkedAt: now,
        );
      }
      final newer = isNewerVersion(
        remoteVersion: release.tagName,
        currentVersion: version,
      );
      return UpdateCheckResult(
        status: newer
            ? UpdateCheckStatus.updateAvailable
            : UpdateCheckStatus.upToDate,
        currentVersion: version,
        release: release,
        checkedAt: now,
      );
    } catch (e) {
      return UpdateCheckResult(
        status: UpdateCheckStatus.error,
        currentVersion: version,
        errorMessage: 'Could not check for updates: $e',
        checkedAt: now,
      );
    }
  }
}
