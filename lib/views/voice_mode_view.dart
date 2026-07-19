import 'dart:async';
import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import '../services/chat_service.dart';
import '../services/tts_service.dart';
import '../widgets/listening_ring.dart';
import '../widgets/mic_button.dart';

class VoiceModeView extends StatefulWidget {
  const VoiceModeView({super.key});

  @override
  State<VoiceModeView> createState() => _VoiceModeViewState();
}

enum VoiceMode { pushToTalk, alwaysListen }

class _VoiceModeViewState extends State<VoiceModeView> {
  final stt.SpeechToText _speech = stt.SpeechToText();
  final ChatService _chatService = ChatService();
  final TtsService _ttsService = TtsService();

  VoiceMode _voiceMode = VoiceMode.pushToTalk;
  bool _isListening = false;
  bool _isProcessing = false;
  bool _isSpeaking = false;
  String _lastWords = '';
  Timer? _silenceTimer;
  Timer? _continuousListenTimer;
  static const Duration _silenceTimeout = Duration(seconds: 2);
  static const Duration _listenDuration = Duration(seconds: 10);

  @override
  void initState() {
    super.initState();
    _initSpeech();
  }

  Future<void> _initSpeech() async {
    bool available = await _speech.initialize();
    if (!available) {
      // Handle error
    }
  }

  void _toggleVoiceMode() {
    setState(() {
      if (_voiceMode == VoiceMode.pushToTalk) {
        _voiceMode = VoiceMode.alwaysListen;
        _startContinuousListening();
      } else {
        _voiceMode = VoiceMode.pushToTalk;
        _stopContinuousListening();
      }
    });
  }

  void _startContinuousListening() {
    _startListening();
    // Restart listening periodically to avoid timeout
    _continuousListenTimer = Timer.periodic(_listenDuration, (_) {
      if (_voiceMode == VoiceMode.alwaysListen && !_isProcessing && !_isSpeaking) {
        _stopListening();
        _startListening();
      }
    });
  }

  void _stopContinuousListening() {
    _continuousListenTimer?.cancel();
    _continuousListenTimer = null;
    _stopListening();
  }

  void _startListening() {
    if (_isListening || _isProcessing || _isSpeaking) return;
    setState(() => _isListening = true);
    _speech.listen(
      onResult: (result) {
        setState(() => _lastWords = result.recognizedWords);
        if (result.finalResult) {
          _onSpeechResult(result.recognizedWords);
        }
      },
      listenFor: _listenDuration,
      pauseFor: _silenceTimeout,
      partialResults: true,
      cancelOnError: true,
      listenMode: stt.ListenMode.confirmation,
    );
    // Reset silence timer on each new speech
    _silenceTimer?.cancel();
    _silenceTimer = Timer(_silenceTimeout, () {
      if (_isListening && _lastWords.isNotEmpty) {
        _stopListening();
        _processAndSend(_lastWords);
      }
    });
  }

  void _stopListening() {
    _silenceTimer?.cancel();
    if (_isListening) {
      _speech.stop();
      setState(() => _isListening = false);
    }
  }

  void _onSpeechResult(String words) {
    if (words.isNotEmpty) {
      _stopListening();
      _processAndSend(words);
    }
  }

  Future<void> _processAndSend(String words) async {
    setState(() => _isProcessing = true);
    // Send message via chat service
    await _chatService.sendMessage(words);
    // Get response and speak it
    String response = await _chatService.getLastResponse();
    setState(() => _isProcessing = false);
    _speakResponse(response);
  }

  Future<void> _speakResponse(String text) async {
    setState(() => _isSpeaking = true);
    await _ttsService.speak(text);
    setState(() => _isSpeaking = false);
    // If always listening, restart
    if (_voiceMode == VoiceMode.alwaysListen && mounted) {
      _startListening();
    }
  }

  // Push-to-talk: called from mic button
  void _onMicPressed() {
    if (_voiceMode == VoiceMode.pushToTalk) {
      _startListening();
    }
  }

  void _onMicReleased() {
    if (_voiceMode == VoiceMode.pushToTalk) {
      _stopListening();
      if (_lastWords.isNotEmpty) {
        _processAndSend(_lastWords);
      }
    }
  }

  @override
  void dispose() {
    _stopContinuousListening();
    _silenceTimer?.cancel();
    _speech.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Listening indicator
            if (_isListening || _isProcessing || _isSpeaking)
              ListeningRing(
                isListening: _isListening,
                isProcessing: _isProcessing,
                isSpeaking: _isSpeaking,
              )
            else
              const Text(
                'Tap mic to speak',
                style: TextStyle(color: Colors.white54, fontSize: 18),
              ),
            const SizedBox(height: 40),
            // Mic button or always-listening indicator
            if (_voiceMode == VoiceMode.pushToTalk)
              MicButton(
                onPressed: _onMicPressed,
                onReleased: _onMicReleased,
              )
            else
              Column(
                children: [
                  Icon(
                    Icons.hearing,
                    color: Colors.cyanAccent,
                    size: 48,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Always listening',
                    style: TextStyle(color: Colors.cyanAccent, fontSize: 16),
                  ),
                ],
              ),
            const SizedBox(height: 20),
            // Toggle button
            ElevatedButton.icon(
              onPressed: _toggleVoiceMode,
              icon: Icon(
                _voiceMode == VoiceMode.pushToTalk
                    ? Icons.mic
                    : Icons.mic_off,
              ),
              label: Text(
                _voiceMode == VoiceMode.pushToTalk
                    ? 'Switch to Always-Listen'
                    : 'Switch to Push-to-Talk',
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.cyanAccent,
                foregroundColor: Colors.black,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
