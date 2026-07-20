import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

/// Sends "add a feature" / "update the app" style requests to the "Jarvis
/// Self-Update" n8n workflow, which calls an LLM to draft a single-file
/// code change, pushes it to a branch on the app's GitHub repo, and opens
/// a PR for review (see README: "Self-update pipeline"). CI builds every
/// PR; the reply includes a one-tap merge link (also sent via Telegram) —
/// tapping it is the actual approval step, kept human-triggered on
/// purpose rather than auto-merging.
class SelfUpdateService {
  static const String webhookUrl =
      'http://63.250.60.211:5678/webhook/jarvis-self-update';

  static final RegExp _mergeLinkPattern = RegExp(
    r'https?://[^\s]+jarvis-merge-pr\?pr=\d+',
    caseSensitive: false,
  );

  /// Returns the tap-to-merge link in [text] if present, or null.
  static String? findMergeLink(String text) {
    return _mergeLinkPattern.firstMatch(text)?.group(0);
  }

  /// Opens the merge link, which hits the n8n webhook that actually merges
  /// the PR and shows a plain confirmation page.
  static Future<bool> openMergeLink(String link) async {
    try {
      return await launchUrl(Uri.parse(link), mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  static const List<String> _updateKeywords = [
    'update the app',
    'update jarvis',
    'update yourself',
    'rebuild the app',
    'add a feature',
    'add this feature',
    'add a button',
    'add a screen',
    'add a page',
    'modify the app',
    'change the app',
    'change your code',
    'edit your code',
    'new version of the app',
  ];

  /// Whether [text] reads like a request to modify/update the app itself.
  static bool looksLikeUpdateRequest(String text) {
    final lower = text.toLowerCase();
    return _updateKeywords.any(lower.contains);
  }

  Future<String> requestChange(String description) async {
    try {
      final res = await http
          .post(
            Uri.parse(webhookUrl),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({'request': description}),
          )
          .timeout(const Duration(seconds: 30));

      if (res.statusCode < 200 || res.statusCode >= 300) {
        return 'Self-update request failed (${res.statusCode}): ${res.body}';
      }
      final decoded = jsonDecode(res.body) as Map<String, dynamic>;
      return (decoded['message'] ?? 'Change request submitted.').toString();
    } catch (e) {
      return 'Could not reach the self-update workflow: $e';
    }
  }
}
