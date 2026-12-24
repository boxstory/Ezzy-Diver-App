import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config.dart';

/// A newer release discovered on GitHub Releases.
class UpdateInfo {
  /// Normalized version, e.g. `1.3.0` (no leading `v`).
  final String version;

  /// `browser_download_url` of the `.apk` asset.
  final String apkUrl;

  /// Release notes (the release `body`), may be empty.
  final String notes;

  const UpdateInfo({
    required this.version,
    required this.apkUrl,
    required this.notes,
  });

  /// Build from a GitHub `releases/latest` payload. Returns null when the
  /// payload carries no `.apk` asset (nothing installable) or no tag.
  static UpdateInfo? parse(Map<String, dynamic> json) {
    final tag = (json['tag_name'] as String?)?.trim() ?? '';
    final assets = ((json['assets'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>();
    String? url;
    for (final a in assets) {
      final name = (a['name'] as String?)?.toLowerCase() ?? '';
      if (name.endsWith('.apk')) {
        url = a['browser_download_url'] as String?;
        if (url != null) break;
      }
    }
    if (tag.isEmpty || url == null) return null;
    return UpdateInfo(
      version: _normalize(tag),
      apkUrl: url,
      notes: (json['body'] as String?)?.trim() ?? '',
    );
  }

  static String _normalize(String v) {
    final t = v.trim();
    return t.toLowerCase().startsWith('v') ? t.substring(1) : t;
  }
}

/// Checks GitHub Releases for a newer APK of this app.
///
/// The release repo is public (see [AppConfig.githubOwner] /
/// [AppConfig.githubRepo]), so the APK's `browser_download_url` is directly
/// downloadable — no token needed. Downloading + installing is handled
/// separately by the update dialog via the `ota_update` plugin.
class UpdateService {
  UpdateService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  /// Shared instance used by the UI.
  static final UpdateService instance = UpdateService();

  Uri get _latestReleaseUri => Uri.https(
        'api.github.com',
        '/repos/${AppConfig.githubOwner}/${AppConfig.githubRepo}/releases/latest',
      );

  /// Returns the latest release when it is newer than [currentVersion]
  /// (defaults to the running build), otherwise null. `releases/latest`
  /// already excludes drafts and pre-releases.
  ///
  /// Throws on network failure or an unexpected GitHub response so the caller
  /// can tell "up to date" (null) apart from "couldn't check" (exception).
  Future<UpdateInfo?> checkForUpdate({
    String currentVersion = AppConfig.version,
  }) async {
    final res = await _client.get(
      _latestReleaseUri,
      headers: const {'Accept': 'application/vnd.github+json'},
    ).timeout(AppConfig.requestTimeout);

    // 404 = no published release yet; treat as "nothing to update to".
    if (res.statusCode == 404) return null;
    if (res.statusCode != 200) {
      throw Exception('GitHub returned HTTP ${res.statusCode}');
    }

    final info = UpdateInfo.parse(
        jsonDecode(res.body) as Map<String, dynamic>);
    if (info == null) return null;
    return isNewer(currentVersion, info.version) ? info : null;
  }

  /// True when [latest] is a higher semantic version than [current].
  /// Compares dot-separated numeric components (so 1.10.0 > 1.9.0);
  /// build (`+n`) and pre-release (`-x`) suffixes are ignored, and any
  /// missing or non-numeric component counts as 0.
  static bool isNewer(String current, String latest) {
    final c = _parts(current);
    final l = _parts(latest);
    final n = c.length > l.length ? c.length : l.length;
    for (var i = 0; i < n; i++) {
      final a = i < c.length ? c[i] : 0;
      final b = i < l.length ? l[i] : 0;
      if (b != a) return b > a;
    }
    return false;
  }

  static List<int> _parts(String v) {
    final core = v.trim().split('+').first.split('-').first;
    return core.split('.').map((s) => int.tryParse(s.trim()) ?? 0).toList();
  }
}
