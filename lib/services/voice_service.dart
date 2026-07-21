import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

import '../models/chat_message.dart';

/// Service responsible for text-to-speech (TTS) and speech-to-text (STT).
///
/// Handles speaking messages aloud, listening for voice input, and
/// managing the audio state of the app.
class VoiceService extends ChangeNotifier {
  static final VoiceService _instance = VoiceService._internal();
  factory VoiceService() => _instance;
  VoiceService._internal();

  final FlutterTts _tts = FlutterTts();
  final stt.SpeechToText _speech = stt.SpeechToText();

  bool _isSpeaking = false;
  bool _isListening = false;
  bool _isInitialized = false;
  String _selectedVoice = '';
  double _volume = 0.0;

  bool get isSpeaking => _isSpeaking;
  bool get isListening => _isListening;
  bool get isInitialized => _isInitialized;
  String get selectedVoice => _selectedVoice;
  double get volume => _volume;

  /// Callback for real-time sound level during listening.
  void Function(double level)? onSoundLevelChange;

  /// Initialize TTS and STT.
  Future<void> initialize() async {
    if (_isInitialized) return;

    // Initialize TTS
    _tts.setStartHandler(() {
      _isSpeaking = true;
      notifyListeners();
    });

    _tts.setCompletionHandler(() {
      _isSpeaking = false;
      notifyListeners();
    });

    _tts.setErrorHandler((msg) {
      _isSpeaking = false;
      notifyListeners();
      debugPrint('TTS Error: $msg');
    });

    // Set default voice (prefer en-GB)
    await _setDefaultVoice();

    // Initialize STT
    bool available = await _speech.initialize(
      onStatus: (status) {
        debugPrint('Speech status: $status');
      },
      onError: (error) {
        debugPrint('Speech error: $error');
        _isListening = false;
        notifyListeners();
      },
    );

    if (available) {
      _isInitialized = true;
      notifyListeners();
    } else {
      debugPrint('Speech recognition not available');
    }
  }

  /// Speak the given text aloud.
  ///
  /// Sanitizes the text by removing markdown formatting, arrows, and other
  /// symbols that shouldn't be spoken.
  Future<void> speak(String text) async {
    if (text.isEmpty) return;

    // Sanitize text for TTS
    String sanitized = _sanitizeForTTS(text);

    await _tts.setLanguage('en-US');
    await _tts.setPitch(1.0);
    await _tts.setSpeechRate(0.5);

    if (_selectedVoice.isNotEmpty) {
      await _tts.setVoice({'name': _selectedVoice});
    }

    await _tts.speak(sanitized);
  }

  /// Speak a [ChatMessage]'s text aloud.
  Future<void> speakMessage(ChatMessage message) async {
    await speak(message.text);
  }

  /// Stop any ongoing speech.
  Future<void> stopSpeaking() async {
    await _tts.stop();
    _isSpeaking = false;
    notifyListeners();
  }

  /// Start listening for voice input.
  ///
  /// [onResult] is called with the recognized text when listening completes.
  /// [onSoundLevelChange] is called with the current sound level (0.0-1.0)
  /// during listening, if provided.
  Future<void> startListening({
    required void Function(String text) onResult,
    void Function(double level)? onSoundLevelChange,
  }) async {
    if (_isListening) return;

    if (!_isInitialized) {
      await initialize();
    }

    if (!_speech.isAvailable) {
      debugPrint('Speech recognition not available');
      return;
    }

    this.onSoundLevelChange = onSoundLevelChange;

    _isListening = true;
    notifyListeners();

    await _speech.listen(
      onResult: (result) {
        if (result.finalResult) {
          onResult(result.recognizedWords);
          _isListening = false;
          notifyListeners();
        }
      },
      listenFor: const Duration(seconds: 30),
      pauseFor: const Duration(seconds: 3),
      partialResults: true,
      onSoundLevelChange: (level) {
        _volume = level;
        this.onSoundLevelChange?.call(level);
      },
      localeId: 'en_US',
    );
  }

  /// Stop listening for voice input.
  Future<void> stopListening() async {
    if (!_isListening) return;
    await _speech.stop();
    _isListening = false;
    notifyListeners();
  }

  /// Get available English voices for TTS.
  Future<List<dynamic>> getVoices() async {
    try {
      final voices = await _tts.getVoices;
      if (voices is List) {
        // Filter to English voices
        return voices.where((voice) {
          if (voice is Map) {
            final name = voice['name']?.toString().toLowerCase() ?? '';
            final locale = voice['locale']?.toString().toLowerCase() ?? '';
            return name.contains('en-') || locale.contains('en-');
          }
          return false;
        }).toList();
      }
    } catch (e) {
      debugPrint('Error getting voices: $e');
    }
    return [];
  }

  /// Set the TTS voice by name.
  Future<void> setVoice(String voiceName) async {
    _selectedVoice = voiceName;
    await _tts.setVoice({'name': voiceName});
    notifyListeners();
  }

  /// Check if a language is available for TTS.
  Future<bool> isLanguageAvailable(String language) async {
    try {
      final result = await _tts.isLanguageAvailable(language);
      return result == true;
    } catch (e) {
      return false;
    }
  }

  /// Set the default voice (prefer en-GB).
  Future<void> _setDefaultVoice() async {
    try {
      final voices = await getVoices();
      if (voices.isNotEmpty) {
        // Prefer en-GB voice
        final enGB = voices.cast<Map<dynamic, dynamic>>().where((v) {
          final name = v['name']?.toString().toLowerCase() ?? '';
          final locale = v['locale']?.toString().toLowerCase() ?? '';
          return name.contains('en-gb') || locale.contains('en-gb');
        }).toList();

        if (enGB.isNotEmpty) {
          _selectedVoice = enGB.first['name']?.toString() ?? '';
        } else {
          // Fall back to first English voice
          _selectedVoice = voices.first['name']?.toString() ?? '';
        }

        if (_selectedVoice.isNotEmpty) {
          await _tts.setVoice({'name': _selectedVoice});
        }
      }
    } catch (e) {
      debugPrint('Error setting default voice: $e');
    }
  }

  /// Sanitize text for TTS by removing markdown and special characters.
  String _sanitizeForTTS(String text) {
    // Remove markdown bold/italic
    text = text.replaceAll(RegExp(r'\*{1,2}(.*?)\*{1,2}'), '$1');
    // Remove markdown links [text](url)
    text = text.replaceAll(RegExp(r'\[(.*?)\]\(.*?\)'), '$1');
    // Remove arrows like ->, =>
    text = text.replaceAll(RegExp(r'[-=]>'), ' ');
    // Remove underscores used for emphasis
    text = text.replaceAll(RegExp(r'_(.*?)_'), '$1');
    // Remove bullet points
    text = text.replaceAll(RegExp(r'^[\s]*[-*+]\s', multiLine: true), '');
    // Remove code blocks
    text = text.replaceAll(RegExp(r'[\s\S]*?'), '');
    text = text.replaceAll(RegExp(r'`([^`]+)`'), '$1');
    // Remove extra whitespace
    text = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    return text;
  }

  @override
  void dispose() {
    _tts.stop();
    _speech.stop();
    super.dispose();
  }
}
