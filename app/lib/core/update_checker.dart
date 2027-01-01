import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Metadata for the latest GitHub Release of Amirvpn.
class AppReleaseInfo {
  const AppReleaseInfo({
    required this.version,
    required this.tagName,
    required this.htmlUrl,
    this.name = '',
    this.notes = '',
    this.downloadUrl = '',
  });

  final String version;
  final String tagName;
  final String htmlUrl;
  final String name;
  final String notes;
  final String downloadUrl;

  String get bestUrl => downloadUrl.isNotEmpty ? downloadUrl : htmlUrl;
}

/// Checks GitHub Releases (`amirebrahimi8394-netizen/Amirvpn`) for newer
/// versions of Amirvpn and selects the best download asset for the current OS.
class UpdateChecker {
  UpdateChecker({
    this.repoOwner = 'amirebrahimi8394-netizen',
    this.repoName = 'Amirvpn',
    http.Client? httpClient,
  }) : _httpClient = httpClient ?? http.Client();

  static const String builtAppVersion = String.fromEnvironment(
    'APP_VERSION',
    defaultValue: '0.4.1',
  );

  final String repoOwner;
  final String repoName;
  final http.Client _httpClient;

  Uri get latestReleaseApiUri => Uri.https(
        'api.github.com',
        '/repos/$repoOwner/$repoName/releases/latest',
      );

  /// Normalizes a tag or version like `v0.2.1+5` -> `0.2.1`.
  static String normalizeVersion(String raw) {
    var s = raw.trim();
    if (s.startsWith('v') || s.startsWith('V')) {
      s = s.substring(1);
    }
    final plusIdx = s.indexOf('+');
    if (plusIdx >= 0) {
      s = s.substring(0, plusIdx);
    }
    final dashIdx = s.indexOf('-');
    if (dashIdx >= 0) {
      s = s.substring(0, dashIdx);
    }
    return s.trim();
  }

  /// Returns true when [candidate] is strictly newer than [current] (SemVer).
  static bool isNewerVersion(String candidate, String current) {
    final a = normalizeVersion(candidate)
        .split('.')
        .map((String part) => int.tryParse(part) ?? 0)
        .toList();
    final b = normalizeVersion(current)
        .split('.')
        .map((String part) => int.tryParse(part) ?? 0)
        .toList();
    final len = a.length > b.length ? a.length : b.length;
    for (int i = 0; i < len; i++) {
      final av = i < a.length ? a[i] : 0;
      final bv = i < b.length ? b[i] : 0;
      if (av != bv) return av > bv;
    }
    return false;
  }

  /// Fetches the latest GitHub release and returns [AppReleaseInfo] if it is
  /// newer than [currentVersion], or `null` if already up to date.
  Future<AppReleaseInfo?> checkForUpdate({
    required String currentVersion,
    String? platformOverride,
  }) async {
    final resp = await _httpClient.get(
      latestReleaseApiUri,
      headers: const <String, String>{
        'Accept': 'application/vnd.github+json',
        'User-Agent': 'Amirvpn-App',
      },
    ).timeout(const Duration(seconds: 10));

    if (resp.statusCode == 404) {
      // No GitHub Release published yet.
      return null;
    }
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw Exception('GitHub API HTTP ${resp.statusCode}');
    }

    final decoded = jsonDecode(utf8.decode(resp.bodyBytes));
    if (decoded is! Map<String, dynamic>) return null;

    final tagName = (decoded['tag_name'] as String?)?.trim() ?? '';
    final version = normalizeVersion(tagName);
    if (version.isEmpty) return null;
    if (!isNewerVersion(version, currentVersion)) return null;

    final htmlUrl = (decoded['html_url'] as String?)?.trim() ??
        'https://github.com/$repoOwner/$repoName/releases/latest';
    final name = (decoded['name'] as String?)?.trim() ?? tagName;
    final notes = (decoded['body'] as String?)?.trim() ?? '';
    final assets = (decoded['assets'] as List<dynamic>?) ?? const <dynamic>[];
    final downloadUrl = _pickAssetUrl(
      assets,
      platform: platformOverride ?? _currentPlatformName(),
    );

    return AppReleaseInfo(
      version: version,
      tagName: tagName,
      htmlUrl: htmlUrl,
      name: name,
      notes: notes,
      downloadUrl: downloadUrl,
    );
  }

  static String _currentPlatformName() {
    if (kIsWeb) return 'web';
    if (Platform.isWindows) return 'windows';
    if (Platform.isAndroid) return 'android';
    if (Platform.isLinux) return 'linux';
    if (Platform.isMacOS) return 'macos';
    return 'other';
  }

  static String _pickAssetUrl(
    List<dynamic> assets, {
    required String platform,
  }) {
    final parsed = <({String name, String url})>[];
    for (final item in assets) {
      if (item is Map<String, dynamic>) {
        final name = ((item['name'] as String?) ?? '').toLowerCase();
        final url = ((item['browser_download_url'] as String?) ?? '').trim();
        if (name.isNotEmpty && url.startsWith('https://')) {
          parsed.add((name: name, url: url));
        }
      }
    }
    if (parsed.isEmpty) return '';

    String findFirst(bool Function(String name) test) {
      for (final item in parsed) {
        if (test(item.name)) return item.url;
      }
      return '';
    }

    switch (platform) {
      case 'windows':
        final setup = findFirst(
          (String n) => n.contains('windows') && n.endsWith('.exe'),
        );
        if (setup.isNotEmpty) return setup;
        return findFirst(
          (String n) => n.contains('windows') && n.endsWith('.zip'),
        );
      case 'android':
        final arm64 = findFirst(
          (String n) => n.contains('arm64') && n.endsWith('.apk'),
        );
        if (arm64.isNotEmpty) return arm64;
        final universal = findFirst(
          (String n) => n.contains('universal') && n.endsWith('.apk'),
        );
        if (universal.isNotEmpty) return universal;
        return findFirst((String n) => n.endsWith('.apk'));
      case 'linux':
        final deb = findFirst(
          (String n) => n.contains('linux') && n.endsWith('.deb'),
        );
        if (deb.isNotEmpty) return deb;
        return findFirst(
          (String n) => n.contains('linux') && n.endsWith('.tar.gz'),
        );
      default:
        return '';
    }
  }

  void dispose() {
    _httpClient.close();
  }
}
