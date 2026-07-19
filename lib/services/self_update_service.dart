import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Sends "add a feature" / "update the app" style requests to the "Jarvis
/// Self-Update" n8n workflow, which calls an LLM to draft a single-file
/// code change, pushes it to a branch on the app's GitHub repo, and opens
/// a PR for review (see README: "Self-update pipeline"). CI builds every
/// PR; merging and tagging a release is what [UpdateService] picks up.
class SelfUpdateService {
  static const String webhookUrl =
      'http://63.250.60.211:5678/webhook/jarvis-self-update';

  static const String _autoModeKey = 'self_update_auto_mode';
  static bool _autoMode = false;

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

  /// Loads the persisted auto-merge preference. Call once at startup.
  static Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _autoMode = prefs.getBool(_autoModeKey) ?? false;
  }

  /// When true, approved self-update requests are flagged `autoMerge: true`
  /// in the webhook payload. Off by default: the n8n workflow still only
  /// opens a PR either way (it has no merge step wired in yet) — this flag
  /// exists so that capability can be added server-side without another
  /// client release. Turning this on is a deliberate safety-gate decision,
  /// not something to flip silently.
  static bool get autoMode => _autoMode;

  static Future<void> setAutoMode(bool value) async {
    _autoMode = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_autoModeKey, value);
  }

  Future<String> requestChange(String description) async {
    try {
      final res = await http
          .post(
            Uri.parse(webhookUrl),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'request': description,
              'autoMerge': _autoMode,
            }),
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
