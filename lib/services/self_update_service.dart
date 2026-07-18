import 'dart:convert';

import 'package:http/http.dart' as http;

/// Sends "add a feature" / "update the app" style requests to an n8n
/// workflow that's meant to: call an LLM to draft a code change, push it
/// to the app's GitHub repo, and let CI build + publish a new release for
/// [UpdateService] to pick up.
///
/// That workflow doesn't exist yet — [webhookUrl] is intentionally blank
/// until it's set up (see README: "Self-update pipeline"). Until then this
/// fails safely with an explanatory message instead of erroring.
class SelfUpdateService {
  /// Set once the n8n webhook workflow is created, e.g.
  /// 'http://63.250.60.211:5678/webhook/jarvis-self-update'.
  static const String webhookUrl = '';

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
    if (webhookUrl.isEmpty) {
      return "Self-update isn't wired up yet. The app can request code "
          "changes as soon as the n8n build workflow is configured on the "
          "server — see the README's \"Self-update pipeline\" section for "
          "what that workflow needs to do.";
    }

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
