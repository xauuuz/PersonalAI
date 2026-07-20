import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Wraps speech-to-text (press-to-talk input) and text-to-speech (spoken
/// replies) behind a single service.
///
/// speech_to_text's Windows backend is beta upstream; failures there are
/// swallowed so the app still works via the text field.
class VoiceService {
  final SpeechToText _speech = SpeechToText();
  final FlutterTts _tts = FlutterTts();

  bool _speechAvailable = false;
  bool get speechAvailable => _speechAvailable;

  VoidCallback? onSpeechStart;
  VoidCallback? onSpeechComplete;

  /// Mic permission must be granted *before* `SpeechToText.initialize()` is
  /// called, or Android reports the recognizer as permanently unavailable
  /// for the rest of the app session. Call this before [init].
  Future<bool> ensureMicPermission() async {
    if (kIsDesktop) return true; // desktop mic permission is OS-level, not runtime
    final status = await Permission.microphone.request();
    return status.isGranted;
  }

  Future<void> init() async {
    try {
      final hasPermission = await ensureMicPermission();
      _speechAvailable = hasPermission &&
          await _speech.initialize(
            onError: (e) => debugPrint('speech_to_text error: $e'),
            onStatus: (s) => debugPrint('speech_to_text status: $s'),
          );
    } catch (e) {
      debugPrint('speech_to_text initialize failed: $e');
      _speechAvailable = false;
    }

    _tts.setStartHandler(() => onSpeechStart?.call());
    _tts.setCompletionHandler(() => onSpeechComplete?.call());
    _tts.setCancelHandler(() => onSpeechComplete?.call());
    _tts.setErrorHandler((_) => onSpeechComplete?.call());

    await _tts.setSpeechRate(0.5);
    await _tts.setPitch(1.0);
    await _tts.setVolume(1.0);
  }

  /// Re-attempts initialization; call this if the mic button is pressed
  /// while [speechAvailable] is false (e.g. permission was denied at boot
  /// and the user just granted it from system settings).
  Future<bool> retryInit() async {
    if (_speechAvailable) return true;
    await init();
    return _speechAvailable;
  }

  Future<List<dynamic>> getVoices() async {
    final result = await _tts.getVoices;
    return result is List ? result : <dynamic>[];
  }

  Future<void> setVoice(Map<String, String> voice) => _tts.setVoice(voice);

  /// Starts listening; [onResult] fires on every partial/final transcript,
  /// [onSoundLevelChange] fires continuously with the raw mic input level
  /// (roughly -2 to 10, Android's onRmsChanged range) - used to drive the
  /// HUD circle's real-time listening waveform.
  Future<void> startListening({
    required void Function(String text, bool isFinal) onResult,
    void Function(double level)? onSoundLevelChange,
  }) async {
    if (!_speechAvailable) return;
    await _speech.listen(
      onResult: (result) {
        onResult(result.recognizedWords, result.finalResult);
      },
      onSoundLevelChange: onSoundLevelChange,
      listenOptions: SpeechListenOptions(
        listenMode: ListenMode.confirmation,
        partialResults: true,
        cancelOnError: true,
        listenFor: const Duration(seconds: 30),
        pauseFor: const Duration(seconds: 5),
      ),
    );
  }

  Future<void> stopListening() async {
    if (_speech.isListening) {
      await _speech.stop();
    }
  }

  bool get isListening => _speech.isListening;

  /// Strips characters that read badly aloud (markdown emphasis, bullets,
  /// arrows) before handing text to the TTS engine — Jarvis's replies are
  /// plain chat text but can carry markdown-ish formatting.
  String sanitizeForTTS(String text) {
    return text
        .replaceAll(RegExp(r'\s*[─→←↑↓↔↕➡⬅⬆⬇]\s*'), ' ')
        .replaceAll('*', '')
        .replaceAll('_', '')
        .replaceAll(RegExp(r'•\s*'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  Future<void> speak(String text) async {
    final sanitized = sanitizeForTTS(text);
    if (sanitized.isEmpty) return;
    await _tts.stop();
    await _tts.speak(sanitized);
  }

  Future<void> stopSpeaking() => _tts.stop();
}

bool get kIsDesktop => Platform.isWindows || Platform.isLinux || Platform.isMacOS;
