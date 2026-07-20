import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:uuid/uuid.dart';

import '../models/agent_workflow.dart';
import '../models/approval_request.dart';
import '../models/briefing.dart';
import '../models/chat_message.dart';
import '../services/api_service.dart';
import '../services/approval_service.dart';
import '../services/briefing_intent_service.dart';
import '../services/briefing_service.dart';
import '../services/music_service.dart';
import '../services/notification_service.dart';
import '../services/push_notification_handler.dart';
import '../services/self_update_service.dart';
import '../services/storage_service.dart';
import '../services/voice_service.dart';
import '../theme/hud_theme.dart';

/// Jarvis's current overall status, driving the HUD ring / status dot
/// color: blue when idle, yellow while actively doing something, red when
/// the last action failed and hasn't been superseded by a success yet.
/// A pending self-update merge is its own, higher-priority state (green -
/// something needs YOUR action, not Jarvis's).
enum AppStatus { normal, busy, error, actionNeeded }

class JarvisController extends ChangeNotifier with WidgetsBindingObserver {
  final ApiService _api;
  final StorageService _storage;
  final VoiceService _voice;
  final NotificationService _notifications;
  final SelfUpdateService _selfUpdate;
  final BriefingService _briefing;
  late final PushNotificationHandler _push;
  final _uuid = const Uuid();

  // Local notifications are for alerting you to a reply while you're away
  // from the app — pointless (and just noisy) while you're already looking
  // at the chat screen, so they're suppressed whenever the app is
  // foregrounded.
  bool _isForeground = true;

  JarvisController({
    ApiService? api,
    StorageService? storage,
    VoiceService? voice,
    NotificationService? notifications,
    SelfUpdateService? selfUpdate,
    BriefingService? briefing,
    PushNotificationHandler? push,
  })  : _api = api ?? ApiService(),
        _storage = storage ?? StorageService(),
        _voice = voice ?? VoiceService(),
        _notifications = notifications ?? NotificationService(),
        _selfUpdate = selfUpdate ?? SelfUpdateService(),
        _briefing = briefing ?? BriefingService() {
    // App shells that want real push (currently just Android/Firebase)
    // inject their own PushNotificationHandler; anything else - including
    // the Windows build - gets the no-op default.
    _push = push ?? NoopPushNotificationHandler();
    _push.onNotificationTapped = _handlePushTap;
  }

  final List<ChatMessage> messages = [];
  final List<ApprovalRequest> pendingApprovals = [];
  List<AgentWorkflow> agents = [];

  bool serverOnline = false;
  DateTime? lastAction;
  bool isListening = false;
  bool isSpeaking = false;
  bool isSending = false;
  bool voiceReady = false;
  bool voiceOnlyMode = false;
  String liveTranscript = '';

  // Loading indicator for tool calls (e.g., reading files, fetching URLs, calling tools)
  bool _isToolRunning = false;
  bool get isToolRunning => _isToolRunning;

  // Sticks until the next successful action clears it (a health check
  // recovering, or a dispatch completing without throwing) - not a
  // transient "flash red for a second" thing.
  bool _hasError = false;

  /// The merge link from the most recent Jarvis message, if any and if it
  /// hasn't been merged yet (tapping it clears history/moves on naturally
  /// once the reply changes) - drives the green "action needed" state.
  String? get pendingMergeLink {
    for (final m in messages.reversed) {
      if (m.sender != MessageSender.jarvis) continue;
      return SelfUpdateService.findMergeLink(m.text);
    }
    return null;
  }

  AppStatus get status {
    if (pendingMergeLink != null) return AppStatus.actionNeeded;
    if (_hasError) return AppStatus.error;
    if (isSending || isListening || isSpeaking || briefingLoading || _isToolRunning) {
      return AppStatus.busy;
    }
    return AppStatus.normal;
  }

  Color get statusHudColor {
    switch (status) {
      case AppStatus.actionNeeded:
        return HudColors.success;
      case AppStatus.error:
        return HudColors.danger;
      case AppStatus.busy:
        return HudColors.warning;
      case AppStatus.normal:
        return HudColors.accentBright;
    }
  }

  // "What's my day?" briefing requests. requestedBriefing is transient -
  // whoever consumes it (HomeScreen, to push BriefingScreen) must call
  // clearRequestedBriefing() so it doesn't re-trigger on the next rebuild.
  bool briefingLoading = false;
  BriefingData? requestedBriefing;

  void clearRequestedBriefing() => requestedBriefing = null;

  // Same transient-flag pattern for the Job Scout push - tapping it opens
  // JobMatchesScreen. See clearRequestedJobMatches().
  bool requestedJobMatches = false;

  void clearRequestedJobMatches() => requestedJobMatches = false;

  /// Routes a tapped push notification to the right in-app screen: the
  /// 07:30 briefing push opens the briefing (same flow as "what's my
  /// day"), the Job Scout push opens the job matches list.
  Future<void> _handlePushTap(Map<String, dynamic> data) async {
    if (data['type'] == 'jobs') {
      requestedJobMatches = true;
      notifyListeners();
      return;
    }
    if (data['type'] != 'briefing') return;
    try {
      requestedBriefing = await _briefing.getLatestBriefing();
      notifyListeners();
    } catch (e) {
      debugPrint('Could not load briefing from push tap: $e');
    }
  }

  List<Map<String, String>> availableVoices = [];
  Map<String, String>? selectedVoice;

  Timer? _healthTimer;

  Future<void> init() async {
    WidgetsBinding.instance.addObserver(this);

    messages.addAll(await _storage.loadHistory());
    lastAction = await _storage.getLastAction();

    await _notifications.init();
    await _push.init();

    _voice.onSpeechStart = () {
      isSpeaking = true;
      notifyListeners();
    };
    _voice.onSpeechComplete = () {
      isSpeaking = false;
      notifyListeners();
      // Hands-free loop: once Jarvis finishes speaking a reply, start
      // listening again on its own rather than waiting for another mic
      // press - only while still in voice-only mode, and not if a new
      // send is already in flight (e.g. rapid back-to-back turns).
      if (voiceOnlyMode && !isSending) {
        unawaited(startListening());
      }
    };

    await _voice.init();
    voiceReady = _voice.speechAvailable;
    unawaited(_loadVoices());

    await _refreshHealth();
    _healthTimer =
        Timer.periodic(const Duration(seconds: 15), (_) => _refreshHealth());

    unawaited(refreshAgents());
    notifyListeners();
  }

  Future<void> _loadVoices() async {
    try {
      final raw = await _voice.getVoices();
      final all = raw
          .whereType<Map>()
          .map((v) => v.map((k, val) => MapEntry(k.toString(), val.toString())))
          .toList();

      // Only English voices — the device TTS engine's full list mixes in
      // every other installed language, which just buries the English
      // accent options the user actually wants to pick between.
      final english = all.where(_isEnglish).toList();
      availableVoices = english.isNotEmpty ? english : all;

      final savedName = await _storage.getSelectedVoiceName();
      if (savedName != null) {
        selectedVoice = availableVoices
            .cast<Map<String, String>?>()
            .firstWhere((v) => v?['name'] == savedName, orElse: () => null);
      }
      selectedVoice ??= _suggestJarvisVoice();
      if (selectedVoice != null) {
        await _voice.setVoice(selectedVoice!);
      }
    } catch (e) {
      debugPrint('Failed to load TTS voices: $e');
    }
    notifyListeners();
  }

  String _normalizedLocale(Map<String, String> v) =>
      (v['locale'] ?? '').toLowerCase().replaceAll('_', '-');

  bool _isEnglish(Map<String, String> v) => _normalizedLocale(v).startsWith('en');

  /// Best-effort pick of an on-device voice closest to the movie JARVIS:
  /// a British-English male voice. Falls back to any en-GB voice, then any
  /// English voice, then null (system default).
  Map<String, String>? _suggestJarvisVoice() {
    bool isEnGb(Map<String, String> v) => _normalizedLocale(v) == 'en-gb';

    final male = availableVoices.where(
      (v) => isEnGb(v) && (v['name'] ?? '').toLowerCase().contains('male'),
    );
    if (male.isNotEmpty) return male.first;

    final anyGb = availableVoices.where(isEnGb);
    if (anyGb.isNotEmpty) return anyGb.first;

    final anyEnglish = availableVoices.where(_isEnglish);
    if (anyEnglish.isNotEmpty) return anyEnglish.first;

    return null;
  }

  Future<void> selectVoice(Map<String, String> voice) async {
    selectedVoice = voice;
    await _voice.setVoice(voice);
    if (voice['name'] != null) {
      await _storage.setSelectedVoiceName(voice['name']!);
    }
    notifyListeners();
  }

  Future<void> previewVoice() =>
      _voice.speak('Good day. Jarvis online and at your service.');

  void toggleVoiceOnlyMode() {
    voiceOnlyMode = !voiceOnlyMode;
    notifyListeners();
    if (voiceOnlyMode) {
      // Entering voice mode starts listening immediately - hands-free by
      // default. The mic button still works too (e.g. to end a turn early
      // instead of waiting out the silence timeout).
      unawaited(startListening());
    } else if (isListening) {
      unawaited(_voice.stopListening());
      isListening = false;
      liveTranscript = '';
      notifyListeners();
    }
  }

  Future<void> _refreshHealth() async {
    serverOnline = await _api.checkHealth();
    if (!serverOnline) {
      _hasError = true;
    } else if (_hasError) {
      _hasError = false;
    }
    notifyListeners();
  }

  Future<void> refreshAgents() async {
    try {
      agents = await _api.fetchWorkflows();
    } catch (e) {
      debugPrint('Failed to fetch agents: $e');
    }
    notifyListeners();
  }

  int get activeAgentCount => agents.where((a) => a.active).length;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _isForeground = state == AppLifecycleState.resumed;
  }

  /// Entry point for both text and voice input. Applies the approval gate
  /// before anything is sent to the backend.
  Future<void> submitMessage(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;

    // "What's my day?" bypasses the general chat backend entirely - it goes
    // straight to the dedicated Briefing flow so the answer is the actual
    // structured briefing, not the chat agent's best guess at one.
    if (BriefingIntentService.looksLikeBriefingRequest(trimmed)) {
      briefingLoading = true;
      notifyListeners();
      try {
        requestedBriefing = await _briefing.requestBriefingNow();
      } catch (e) {
        _addMessage('Could not put your briefing together: $e', MessageSender.jarvis);
      } finally {
        briefingLoading = false;
        notifyListeners();
      }
      return;
    }

    // Immediate, no-Web-API music handoff: "play some jazz" opens Spotify's
    // search right away, alongside Jarvis still getting the message in case
    // the backend has its own music handling.
    final playQuery = MusicService.extractPlayIntent(trimmed);
    if (playQuery != null) {
      unawaited(MusicService.searchAndOpen(playQuery));
    }

    if (SelfUpdateService.looksLikeUpdateRequest(trimmed)) {
      pendingApprovals.add(ApprovalRequest(
        id: _uuid.v4(),
        message: trimmed,
        reason: 'Requests a self-update — Jarvis would push a code change '
            'to the app.',
        kind: ApprovalKind.selfUpdate,
        createdAt: DateTime.now(),
      ));
      notifyListeners();
      return;
    }

    final reason = ApprovalService.classify(trimmed);
    if (reason != null) {
      pendingApprovals.add(ApprovalRequest(
        id: _uuid.v4(),
        message: trimmed,
        reason: reason,
        createdAt: DateTime.now(),
      ));
      notifyListeners();
      return;
    }

    await _dispatch(trimmed);
  }

  Future<void> approve(ApprovalRequest request) async {
    request.status = ApprovalStatus.approved;
    pendingApprovals.removeWhere((r) => r.id == request.id);
    notifyListeners();

    if (request.kind == ApprovalKind.selfUpdate) {
      await _dispatchSelfUpdate(request.message);
      return;
    }
    await _dispatch(request.message);
  }

  Future<void> _dispatchSelfUpdate(String text) async {
    _addMessage(text, MessageSender.user);
    isSending = true;
    notifyListeners();

    final reply = await _selfUpdate.requestChange(text);
    _addMessage(reply, MessageSender.jarvis);
    unawaited(_voice.speak(reply));
    if (!_isForeground) {
      unawaited(_notifications.notify(title: 'Jarvis', body: reply));
    }

    isSending = false;
    lastAction = DateTime.now();
    await _storage.setLastAction(lastAction!);
    notifyListeners();
  }

  void deny(ApprovalRequest request) {
    request.status = ApprovalStatus.denied;
    pendingApprovals.removeWhere((r) => r.id == request.id);
    notifyListeners();
  }

  Future<void> _dispatch(String text) async {
    _addMessage(text, MessageSender.user);

    isSending = true;
    _isToolRunning = true;
    notifyListeners();

    try {
      final reply = await _api.sendCommand(text);
      _addMessage(reply, MessageSender.jarvis);
      _hasError = false;
      unawaited(_voice.speak(reply));
      if (!_isForeground) {
        unawaited(_notifications.notify(title: 'Jarvis', body: reply));
      }
    } catch (e) {
      final err = 'Error reaching Jarvis: $e';
      _addMessage(err, MessageSender.jarvis);
      _hasError = true;
    } finally {
      isSending = false;
      _isToolRunning = false;
      lastAction = DateTime.now();
      await _storage.setLastAction(lastAction!);
      notifyListeners();
    }
  }

  void _addMessage(String text, MessageSender sender) {
    messages.add(ChatMessage(
      id: _uuid.v4(),
      text: text,
      sender: sender,
      timestamp: DateTime.now(),
    ));
    unawaited(_storage.saveHistory(messages));
    notifyListeners();
  }

  Future<void> clearHistory() async {
    messages.clear();
    await _storage.clearHistory();
    notifyListeners();
  }

  Future<void> startListening() async {
    if (isListening) return; // already going - don't double-start
    if (!voiceReady) {
      // Permission may have been denied at boot and granted later from
      // system settings — give it one more shot instead of staying dead
      // for the rest of the session.
      voiceReady = await _voice.retryInit();
      notifyListeners();
      if (!voiceReady) return;
    }

    final granted = await _voice.ensureMicPermission();
    if (!granted) return;

    isListening = true;
    liveTranscript = '';
    notifyListeners();

    await _voice.startListening(
      onResult: (text, isFinal) {
        liveTranscript = text;
        notifyListeners();
        // speech_to_text ends a listen session on its own after a pause in
        // speech (or the hard time cap) and marks that last result final -
        // that's what makes hands-free work: no mic press required to end
        // a turn, only to start over early if wanted.
        if (isFinal) unawaited(_onListenFinished());
      },
    );
  }

  /// Ends the current listen session, submits whatever was said (or, in
  /// voice-only mode, just re-arms listening if nothing was captured -
  /// e.g. a false trigger from background noise - instead of going silent
  /// until the user manually presses the mic).
  Future<void> _onListenFinished() async {
    if (!isListening) return; // guards the manual-stop + auto-final double-fire
    isListening = false;
    final text = liveTranscript;
    liveTranscript = '';
    notifyListeners();
    if (text.trim().isNotEmpty) {
      await submitMessage(text);
    } else if (voiceOnlyMode) {
      unawaited(startListening());
    }
  }

  Future<void> stopListening() async {
    await _voice.stopListening();
    await _onListenFinished();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _healthTimer?.cancel();
    _api.dispose();
    _briefing.dispose();
    super.dispose();
  }
}
