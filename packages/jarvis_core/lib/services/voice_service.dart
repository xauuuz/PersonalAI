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
    // Slightly below the engine's neutral pitch (1.0) for a calmer, more
    // authoritative read, closer to the movie JARVIS - a bigger shift than
    // this tends to distort synthesis on most engines, so this is deliberately
    // subtle.
    await _tts.setPitch(0.9);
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

  /// Strips everything that reads badly aloud (URLs, markdown, bullets,
  /// numbered lists, arrows, excessive punctuation) before handing text to
  /// the TTS engine — Jarvis's replies carry markdown-ish formatting and
  /// raw links meant for the app's tappable cards, not for speech.
  String sanitizeForTTS(String text) {
    var result = text;

    // URLs - full links (including n8n webhook links, e.g. the tap-to-merge
    // URL) have no place in speech, the app shows them as tappable cards.
    result = result.replaceAll(RegExp(r'(https?:\/\/|www\.)\S+', caseSensitive: false), '');

    // PR/webhook technical identifiers that can appear without a full URL -
    // bare "pull/26", "PR #26", a stray "pr=26" query fragment.
    result = result.replaceAll(RegExp(r'\bpull/\d+\b', caseSensitive: false), '');
    result = result.replaceAll(RegExp(r'\bPR\s*#\d+\b', caseSensitive: false), '');
    result = result.replaceAll(RegExp(r'\bpr=\d+\b', caseSensitive: false), '');

    // Button/chip labels are visual-only and should never be spoken even if
    // they end up in the text somehow (they're not, today - see speak()'s
    // callers - but this is the one place that's guaranteed to run first).
    result = result.replaceAll(RegExp(r'\bTAP TO MERGE UPDATE\b'), '');

    // Dangling "Label:" left behind once the URL/target after it was
    // stripped above (e.g. "Opened PR for review: " with nothing left).
    result = result.replaceAll(RegExp(r':(?=\s*[.!?]|\s*$)', multiLine: true), '');

    // Markdown links [text](url) -> just the visible text
    result = result.replaceAllMapped(RegExp(r'\[([^\]]*)\]\([^)]*\)'), (m) => m.group(1) ?? '');

    // Code fences and inline code
    result = result.replaceAll(RegExp(r'[\s\S]*?'), '');
    result = result.replaceAll('`', '');

    // Headers, blockquotes, horizontal rules at line start
    result = result.replaceAll(RegExp(r'^\s{0,3}#{1,6}\s*', multiLine: true), '');
    result = result.replaceAll(RegExp(r'^\s{0,3}>\s*', multiLine: true), '');
    result = result.replaceAll(RegExp(r'^\s*([-*_])\s*(\1\s*){2,}$', multiLine: true), '');

    // Bullet and numbered list markers at line start
    result = result.replaceAll(RegExp(r'^\s*[-*•]\s+', multiLine: true), '');
    result = result.replaceAll(RegExp(r'^\s*\d+[.)]\s+', multiLine: true), '');

    // Emphasis markers and box-drawing arrows
    result = result.replaceAll(RegExp(r'\*\*|\*|__|_'), '');
    result = result.replaceAll(RegExp(r'\s*[─→←↑↓↔↕➡⬅⬆⬇]\s*'), ' ');

    // Excessive punctuation runs (!!!, ???, ....) collapse to a single mark
    result = result.replaceAllMapped(RegExp(r'([!?.,;:])\1{1,}'), (m) => m.group(1)!);

    return result.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  /// Speaks the given [text] with barge-in support: if speech is already in
  /// progress, it stops the current utterance and starts the new one immediately.
  /// The speech rate is set to a slower value (0.4) for more natural pacing.
  Future<void> speak(String text) async {
    final sanitized = sanitizeForTTS(text);
    if (sanitized.isEmpty) return;
    // Barge-in: stop any ongoing speech before starting new one
    await _tts.stop();
    // Set slower speech rate for more natural pacing
    await _tts.setSpeechRate(0.4);
    await _tts.speak(sanitized);
  }

  Future<void> stopSpeaking() => _tts.stop();
}

bool get kIsDesktop => Platform.isWindows || Platform.isLinux || Platform.isMacOS;
