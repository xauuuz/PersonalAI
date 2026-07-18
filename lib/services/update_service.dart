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
/// generate code or build APKs — something else (a CI workflow triggered
/// by [SelfUpdateService]) has to actually publish a new release first.
/// [versionCheckUrl] is left blank until that pipeline exists; see README.
class UpdateService {
  /// Point this at a GitHub Releases API URL once the build/release
  /// pipeline exists, e.g.
  /// 'https://api.github.com/repos/OWNER/REPO/releases/latest'.
  /// Expected response: GitHub's release JSON shape (tag_name, body,
  /// assets[].browser_download_url for the .apk asset).
  static const String versionCheckUrl = '';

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
      final downloadUrl = (apkAsset['browser_download_url'] ?? '').toString();
      if (tag.isEmpty || downloadUrl.isEmpty) return null;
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
