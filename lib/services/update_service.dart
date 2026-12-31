import 'dart:async';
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
  static const String releasesAtomUrl =
      'https://github.com/$githubOwner/$githubRepo/releases.atom';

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

  /// Extracts a GitHub release tag from a `/releases/latest` redirect `Location` header.
  /// Returns `null` when the redirect points to `/releases` (no published releases yet).
  static String? parseTagFromRedirectLocation(String? location) {
    if (location == null || location.trim().isEmpty) return null;
    final uri = Uri.tryParse(location.trim());
    if (uri == null) return null;
    final segments = uri.pathSegments;
    final tagIdx = segments.indexOf('tag');
    if (tagIdx == -1 || tagIdx + 1 >= segments.length) return null;
    final rawTag = Uri.decodeComponent(segments[tagIdx + 1]).trim();
    return rawTag.isEmpty ? null : rawTag;
  }

  /// Parses the newest release entry from a GitHub `releases.atom` feed.
  /// Avoids the 60 req/hr unauthenticated `api.github.com` REST rate limit.
  static GithubReleaseInfo? parseLatestReleaseFromAtom(String atomXml) {
    final entryMatch = RegExp(
      r'<entry\b[^>]*>([\s\S]*?)</entry>',
      caseSensitive: false,
    ).firstMatch(atomXml);
    if (entryMatch == null) return null;
    final entry = entryMatch.group(1) ?? '';

    String? tag;
    String? releaseUrl;

    final linkMatch = RegExp(
      r'''<link[^>]*href=["']([^"']*/releases/tag/[^"']+)["']''',
      caseSensitive: false,
    ).firstMatch(entry);
    if (linkMatch != null) {
      releaseUrl = linkMatch.group(1)?.trim();
      tag = parseTagFromRedirectLocation(releaseUrl);
    }

    if (tag == null) {
      final idMatch = RegExp(
        r'<id[^>]*>([^<]+)</id>',
        caseSensitive: false,
      ).firstMatch(entry);
      final idText = idMatch?.group(1)?.trim() ?? '';
      final slashIdx = idText.lastIndexOf('/');
      if (slashIdx != -1 && slashIdx + 1 < idText.length) {
        tag = idText.substring(slashIdx + 1).trim();
      }
    }

    if (tag == null || tag.isEmpty) return null;

    final titleMatch = RegExp(
      r'<title[^>]*>([^<]+)</title>',
      caseSensitive: false,
    ).firstMatch(entry);
    final updatedMatch = RegExp(
      r'<updated[^>]*>([^<]+)</updated>',
      caseSensitive: false,
    ).firstMatch(entry);

    final decodedTitle = titleMatch?.group(1)?.trim().replaceAll('&#39;', "'");
    return GithubReleaseInfo(
      tagName: tag,
      version: normalizeVersion(tag),
      htmlUrl: (releaseUrl != null && releaseUrl.isNotEmpty)
          ? releaseUrl
          : 'https://github.com/$githubOwner/$githubRepo/releases/tag/${Uri.encodeComponent(tag)}',
      name: (decodedTitle != null && decodedTitle.isNotEmpty)
          ? decodedTitle
          : tag,
      publishedAt: updatedMatch?.group(1)?.trim(),
    );
  }

  static bool _isRedirectStatus(int code) {
    return code == HttpStatus.movedPermanently ||
        code == HttpStatus.found ||
        code == HttpStatus.seeOther ||
        code == HttpStatus.temporaryRedirect ||
        code == HttpStatus.permanentRedirect;
  }

  static Future<GithubReleaseInfo?> _fetchViaWebRedirect({
    required HttpClient client,
    required String url,
    required Duration timeout,
  }) async {
    final uri = Uri.parse(url);
    final req = await client.headUrl(uri).timeout(timeout);
    req.followRedirects = false;
    req.headers.set(HttpHeaders.userAgentHeader, 'Murajaah-Hifz-App');
    req.headers.set(HttpHeaders.acceptHeader, 'text/html');
    final res = await req.close().timeout(timeout);
    await res.drain<void>().timeout(timeout);

    if (res.statusCode == HttpStatus.notFound) {
      return null;
    }
    if (_isRedirectStatus(res.statusCode)) {
      final loc = res.headers.value(HttpHeaders.locationHeader);
      final tag = parseTagFromRedirectLocation(loc);
      if (tag == null) {
        // Redirects to /releases when no published release exists
        return null;
      }
      final resolvedUrl = (loc != null && loc.isNotEmpty)
          ? uri.resolve(loc).toString()
          : 'https://github.com/$githubOwner/$githubRepo/releases/tag/${Uri.encodeComponent(tag)}';
      return GithubReleaseInfo(
        tagName: tag,
        version: normalizeVersion(tag),
        htmlUrl: resolvedUrl,
        name: tag,
      );
    }
    throw HttpException('GitHub returned HTTP ${res.statusCode}.', uri: uri);
  }

  static Future<GithubReleaseInfo?> _fetchViaAtomFeed({
    required HttpClient client,
    required String url,
    required Duration timeout,
  }) async {
    final uri = Uri.parse(url);
    final req = await client.getUrl(uri).timeout(timeout);
    req.headers.set(HttpHeaders.userAgentHeader, 'Murajaah-Hifz-App');
    req.headers.set(HttpHeaders.acceptHeader, 'application/atom+xml, application/xml, text/xml');
    final res = await req.close().timeout(timeout);
    final body = await res.transform(utf8.decoder).join().timeout(timeout);
    if (res.statusCode == HttpStatus.notFound) {
      return null;
    }
    if (res.statusCode != HttpStatus.ok) {
      throw HttpException('GitHub returned HTTP ${res.statusCode}.', uri: uri);
    }
    return parseLatestReleaseFromAtom(body);
  }

  /// Queries GitHub Releases for the latest published release.
  /// Uses the public `/releases/latest` redirect first, with `releases.atom`
  /// as fallback — both avoid `api.github.com`'s strict 60 req/hr per-IP
  /// rate limit that causes HTTP 403 errors on shared/mobile networks.
  /// Returns `null` if the repository has no published releases yet.
  static Future<GithubReleaseInfo?> fetchLatestRelease({
    String redirectUrl = releasesPageUrl,
    String atomUrl = releasesAtomUrl,
    Duration timeout = const Duration(seconds: 10),
  }) async {
    final client = HttpClient()..connectionTimeout = timeout;
    Object? redirectError;
    try {
      try {
        return await _fetchViaWebRedirect(
          client: client,
          url: redirectUrl,
          timeout: timeout,
        );
      } catch (e) {
        redirectError = e;
      }

      try {
        return await _fetchViaAtomFeed(
          client: client,
          url: atomUrl,
          timeout: timeout,
        );
      } catch (_) {
        if (redirectError != null) rethrow;
        rethrow;
      }
    } finally {
      client.close(force: true);
    }
  }

  static String _friendlyErrorMessage(Object error) {
    if (error is SocketException) {
      return 'No internet connection. Please check your network and try again.';
    }
    if (error is TimeoutException) {
      return 'Update check timed out. Please try again.';
    }
    if (error is HttpException) {
      final msg = error.message;
      if (msg.contains('403') || msg.contains('429')) {
        return 'GitHub temporarily rate-limited update checks. Please try again later.';
      }
      return 'Could not check for updates: $msg';
    }
    return 'Could not check for updates. Please try again later.';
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
        errorMessage: _friendlyErrorMessage(e),
        checkedAt: now,
      );
    }
  }
}
