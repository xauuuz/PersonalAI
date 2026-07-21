import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/build_file.dart';

class BuildGenerateResult {
  final List<BuildFile> files;
  final String summary;
  BuildGenerateResult({required this.files, required this.summary});
}

class BuildDeployResult {
  final String message;
  final String? mergeLink;
  BuildDeployResult({required this.message, this.mergeLink});
}

/// Talks to the "Jarvis Build Creator" n8n workflow: generating file
/// content from a plain-English request, and deploying (opens a PR) when
/// Done is pressed.
class BuildService {
  static const String _base = 'http://63.250.60.211:5678/webhook/jarvis-build';

  Future<BuildGenerateResult> generate(String command, List<BuildFile> existingFiles) async {
    final res = await http
        .post(
          Uri.parse('$_base/generate'),
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode({
            'command': command,
            'existingFiles': existingFiles.map((f) => f.toJson()).toList(),
          }),
        )
        .timeout(const Duration(seconds: 45));

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Generate failed (${res.statusCode})');
    }
    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    final rawFiles = (decoded['files'] as List?) ?? [];
    return BuildGenerateResult(
      files: rawFiles.whereType<Map<String, dynamic>>().map(BuildFile.fromJson).toList(),
      summary: (decoded['summary'] ?? '').toString(),
    );
  }

  /// Opens a real PR with the generated file(s). Honest scope note: only
  /// the first file in [files] is committed - multi-file commits need
  /// GitHub's git-trees API, which the n8n side doesn't implement yet.
  Future<BuildDeployResult> deploy(List<BuildFile> files, String summary) async {
    final res = await http
        .post(
          Uri.parse('$_base/deploy'),
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode({
            'files': files.map((f) => f.toJson()).toList(),
            'summary': summary,
          }),
        )
        .timeout(const Duration(seconds: 30));

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Deploy failed (${res.statusCode})');
    }
    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    return BuildDeployResult(
      message: (decoded['message'] ?? 'Deployed.').toString(),
      mergeLink: decoded['mergeLink']?.toString(),
    );
  }
}
