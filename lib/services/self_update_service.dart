import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/approval_kind.dart';
import 'api_service.dart';

class SelfUpdateService {
  static const String _webhookUrlKey = 'self_update_webhook_url';
  static const String _autoModeKey = 'self_update_auto_mode';

  static String? _webhookUrl;
  static bool _autoMode = false;

  static Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _webhookUrl = prefs.getString(_webhookUrlKey) ??
        'http://63.250.60.211:5678/webhook/self-update';
    _autoMode = prefs.getBool(_autoModeKey) ?? false;
  }

  static bool get autoMode => _autoMode;

  static Future<void> setAutoMode(bool value) async {
    _autoMode = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_autoModeKey, value);
  }

  static Future<void> setWebhookUrl(String url) async {
    _webhookUrl = url;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_webhookUrlKey, url);
  }

  static Future<bool> submitUpdateRequest(String requestText) async {
    if (_webhookUrl == null || _webhookUrl!.isEmpty) return false;
    try {
      final response = await http.post(
        Uri.parse(_webhookUrl!),
        headers: {
          'Content-Type': 'application/json',
          if (ApiService.apiKey != null) 'X-N8N-API-KEY': ApiService.apiKey!,
        },
        body: jsonEncode({
          'request': requestText,
          'autoMerge': _autoMode,
          'source': 'app',
        }),
      );
      return response.statusCode == 200;
    } catch (e) {
      return false;
    }
  }

  static bool isSelfUpdateRequest(String text) {
    final lower = text.toLowerCase();
    return lower.contains('update') ||
        lower.contains('add feature') ||
        lower.contains('change') ||
        lower.contains('new file') ||
        lower.contains('modify') ||
        lower.contains('self-update');
  }
}
