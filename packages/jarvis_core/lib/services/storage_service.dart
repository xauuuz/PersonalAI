import 'package:shared_preferences/shared_preferences.dart';

import '../models/chat_message.dart';

class StorageService {
  static const _chatHistoryKey = 'jarvis_chat_history';
  static const _lastActionKey = 'jarvis_last_action';
  static const _selectedVoiceKey = 'jarvis_selected_voice_name';
  static const _savedJobIdsKey = 'jarvis_saved_job_ids';
  static const _dismissedJobIdsKey = 'jarvis_dismissed_job_ids';

  Future<List<ChatMessage>> loadHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_chatHistoryKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      return ChatMessage.decodeList(raw);
    } catch (_) {
      return [];
    }
  }

  Future<void> saveHistory(List<ChatMessage> messages) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_chatHistoryKey, ChatMessage.encodeList(messages));
  }

  Future<void> clearHistory() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_chatHistoryKey);
  }

  Future<void> setLastAction(DateTime timestamp) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_lastActionKey, timestamp.toIso8601String());
  }

  Future<DateTime?> getLastAction() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_lastActionKey);
    if (raw == null) return null;
    return DateTime.tryParse(raw);
  }

  Future<void> setSelectedVoiceName(String name) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_selectedVoiceKey, name);
  }

  Future<String?> getSelectedVoiceName() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_selectedVoiceKey);
  }

  /// Job matches are refreshed daily by the Job Scout workflow, so save/
  /// dismiss decisions are kept client-side keyed by job id rather than
  /// synced back to n8n - the next scout run just won't re-surface a
  /// dismissed id, and a saved one stays starred if it reappears.
  Future<Set<String>> getSavedJobIds() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_savedJobIdsKey) ?? []).toSet();
  }

  Future<Set<String>> getDismissedJobIds() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_dismissedJobIdsKey) ?? []).toSet();
  }

  Future<void> markJobSaved(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final ids = (prefs.getStringList(_savedJobIdsKey) ?? []).toSet()..add(id);
    await prefs.setStringList(_savedJobIdsKey, ids.toList());
  }

  Future<void> markJobDismissed(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final ids = (prefs.getStringList(_dismissedJobIdsKey) ?? []).toSet()
      ..add(id);
    await prefs.setStringList(_dismissedJobIdsKey, ids.toList());
  }
}
