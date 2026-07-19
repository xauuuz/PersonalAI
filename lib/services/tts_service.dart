import 'package:flutter_tts/flutter_tts.dart';

class TtsService {
  static final TtsService _instance = TtsService._internal();
  factory TtsService() => _instance;
  TtsService._internal();

  final FlutterTts _flutterTts = FlutterTts();

  String? _selectedVoiceId;

  String? get selectedVoiceId => _selectedVoiceId;

  Future<void> setVoice(String voiceId) async {
    _selectedVoiceId = voiceId;
    await _flutterTts.setVoice({"name": voiceId, "locale": voiceId.split('-').first});
  }

  Future<List<dynamic>> get voices => _flutterTts.getVoices;

  /// Strips or replaces punctuation characters that TTS would read aloud.
  /// Currently handles: dashes, arrows, asterisks, underscores, bullets, etc.
  String _sanitizeText(String text) {
    // Replace common symbols with appropriate words or silence
    return text
        .replaceAll(RegExp(r'\s*[─→←↑↓↔↕➡⬅⬆⬇]\s*'), ' ')  // arrows → space
        .replaceAll(RegExp(r'\s*—\s*'), ' — ')  // em dash → pause (comma-like)
        .replaceAll(RegExp(r'\s*–\s*'), ' – ')  // en dash → pause
        .replaceAll(RegExp(r'\s*-\s*'), ' - ')  // hyphen → pause
        .replaceAll('*', '')  // asterisk → remove
        .replaceAll('_', '')  // underscore → remove
        .replaceAll(RegExp(r'•\s*'), '')  // bullet → remove
        .replaceAll(RegExp(r'\s+'), ' ')  // collapse whitespace
        .trim();
  }

  Future<void> speak(String text) async {
    final sanitized = _sanitizeText(text);
    if (sanitized.isEmpty) return;
    await _flutterTts.speak(sanitized);
  }

  Future<void> stop() async {
    await _flutterTts.stop();
  }

  Future<bool> get isLanguageAvailable => _flutterTts.isLanguageAvailable('en-US');
}
