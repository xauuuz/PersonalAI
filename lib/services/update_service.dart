import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

class UpdateInfo {
  final String version;
  final String downloadUrl;
  final String notes;

  UpdateInfo({
    required this.version,
    required this.downloadUrl,
    required this.notes,
  });
}

/// Checks for and installs newer builds of the app itself.
///
/// This is the receiving end of the self-update pipeline: it does not
/// generate code or build APKs — [SelfUpdateService] triggers the n8n
/// workflow that drafts the change, and `.github/workflows/build-apk.yml`
/// publishes a GitHub Release when a `v*` tag is pushed. This just polls
/// that release feed. Expected response: GitHub's release JSON shape
/// (tag_name, body, assets[].browser_download_url for the .apk asset).
class UpdateService {
  /// GitHub's own Releases API needs auth for a private repo — this app
  /// has no GitHub token embedded in it, so it goes through the "Jarvis
  /// Releases Proxy" n8n workflow instead, which holds the real GitHub
  /// credential server-side and mirrors the same response shapes
  /// (`releases/latest` and `releases?per_page=N`) that this class already
  /// expects. Hitting api.github.com directly here always 404's silently
  /// (private repo + no auth) — that was the actual reason update checks
  /// never found anything, independent of whether a release even existed.
  static const String versionCheckUrl =
      'http://63.250.60.211:5678/webhook/jarvis-releases/latest';

  /// Same private-repo problem applies to the .apk asset itself: its
  /// `browser_download_url` is a plain github.com link that 404's without
  /// an authenticated session (proven — a signed-in browser tab makes it
  /// *look* like it works, but this app's http.get never carries auth, so
  /// downloadAndInstall() was silently saving a 9-byte "Not Found" page
  /// instead of the APK). Routed through the same proxy, by asset id.
  static const String _assetDownloadBase =
      'http://63.250.60.211:5678/webhook/jarvis-release-asset';

  /// The full releases list (for rollback/version history), derived from
  /// [versionCheckUrl] by dropping its trailing `/latest`.
  static String get _releasesListUrl =>
      versionCheckUrl.isEmpty ? '' : versionCheckUrl.replaceFirst(RegExp(r'/latest$'), '');

  Future<UpdateInfo?> checkForUpdate() async {
    if (versionCheckUrl.isEmpty) return null;

    final res = await http
        .get(Uri.parse(versionCheckUrl))
        .timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) return null;

    final data = _parseGithubRelease(res.body);
    if (data == null) return null;

    final current = await PackageInfo.fromPlatform();
    if (!_isNewer(data.version, current.version)) return null;
    return data;
  }

  /// Past releases, newest first — for a rollback/version-history view.
  ///
  /// Note: Android refuses to install an APK with a lower version code
  /// than what's currently installed (`INSTALL_FAILED_VERSION_DOWNGRADE`),
  /// so "reinstall an older build" only works after uninstalling the
  /// current app first. A true rollback needs CI to cut a *new* release
  /// (higher version code) containing the old code — e.g. reverting the
  /// bad commit and tagging again — rather than resurrecting an old APK.
  Future<List<UpdateInfo>> listReleases({int limit = 10}) async {
    if (_releasesListUrl.isEmpty) return [];

    final res = await http
        .get(Uri.parse('$_releasesListUrl?per_page=$limit'))
        .timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) return [];

    try {
      final list = jsonDecode(res.body) as List<dynamic>;
      return list
          .map((e) => _parseGithubRelease(jsonEncode(e)))
          .whereType<UpdateInfo>()
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// Parses a GitHub Releases API response, picking the first `.apk` asset.
  UpdateInfo? _parseGithubRelease(String body) {
    try {
      final json = jsonDecode(body) as Map<String, dynamic>;
      final tag = (json['tag_name'] ?? '').toString();
      final notes = (json['body'] ?? '').toString();
      final assets = (json['assets'] as List<dynamic>? ?? []);
      final apkAsset = assets.cast<Map<String, dynamic>>().firstWhere(
            (a) => (a['name'] ?? '').toString().endsWith('.apk'),
            orElse: () => <String, dynamic>{},
          );
      final assetId = apkAsset['id'];
      if (tag.isEmpty || assetId == null) return null;
      final downloadUrl = '$_assetDownloadBase?assetId=$assetId';
      return UpdateInfo(version: tag, downloadUrl: downloadUrl, notes: notes);
    } catch (_) {
      return null;
    }
  }

  bool _isNewer(String remote, String local) {
    List<int> parts(String v) => v
        .replaceFirst(RegExp('^v'), '')
        .split('.')
        .map((p) => int.tryParse(p) ?? 0)
        .toList();

    final r = parts(remote);
    final l = parts(local);
    for (var i = 0; i < r.length || i < l.length; i++) {
      final rv = i < r.length ? r[i] : 0;
      final lv = i < l.length ? l[i] : 0;
      if (rv != lv) return rv > lv;
    }
    return false;
  }

  Future<String> _downloadApk(
    String url, {
    void Function(double progress)? onProgress,
  }) async {
    final dir = await getExternalStorageDirectory() ??
        await getApplicationDocumentsDirectory();
    final updatesDir = Directory('${dir.path}/updates');
    if (!await updatesDir.exists()) {
      await updatesDir.create(recursive: true);
    }
    final file = File('${updatesDir.path}/jarvis-update.apk');

    final request = http.Request('GET', Uri.parse(url));
    final response = await http.Client().send(request);
    final total = response.contentLength ?? 0;
    var received = 0;

    final sink = file.openWrite();
    await response.stream.map((chunk) {
      received += chunk.length;
      if (total > 0) onProgress?.call(received / total);
      return chunk;
    }).pipe(sink);

    return file.path;
  }

  Future<void> downloadAndInstall(
    UpdateInfo info, {
    void Function(double progress)? onProgress,
  }) async {
    final path = await _downloadApk(info.downloadUrl, onProgress: onProgress);
    await OpenFilex.open(path);
  }
}
