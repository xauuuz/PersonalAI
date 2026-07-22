import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:uuid/uuid.dart';

import '../models/agent_workflow.dart';
import '../models/api_entry.dart';
import '../models/app_surface.dart';
import '../models/approval_request.dart';
import '../models/briefing.dart';
import '../models/chat_message.dart';
import '../models/core_state.dart';
import '../models/hud_mode.dart';
import '../services/api_registry_service.dart';
import '../services/api_service.dart';
import '../services/approval_service.dart';
import '../services/briefing_intent_service.dart';
import '../services/briefing_service.dart';
import '../services/device_control_service.dart';
import '../services/music_service.dart';
import '../services/network_intent_service.dart';
import '../services/network_registry_service.dart';
import '../services/network_scanner_service.dart';
import '../services/notification_service.dart';
import '../services/push_notification_handler.dart';
import '../services/screen_intent_service.dart';
import '../services/self_update_service.dart';
import '../services/storage_service.dart';
import '../services/voice_service.dart';
import '../models/network_device.dart';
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
  final NetworkScannerService _scanner;
  final DeviceControlService _deviceControl;
  final NetworkRegistryService _networkRegistry;
  final ApiRegistryService _apiRegistry;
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
    NetworkScannerService? scanner,
    DeviceControlService? deviceControl,
    NetworkRegistryService? networkRegistry,
    ApiRegistryService? apiRegistry,
    PushNotificationHandler? push,
  })  : _api = api ?? ApiService(),
        _storage = storage ?? StorageService(),
        _voice = voice ?? VoiceService(),
        _notifications = notifications ?? NotificationService(),
        _selfUpdate = selfUpdate ?? SelfUpdateService(),
        _briefing = briefing ?? BriefingService(),
        _scanner = scanner ?? NetworkScannerService(),
        _deviceControl = deviceControl ?? DeviceControlService(),
        _networkRegistry = networkRegistry ?? NetworkRegistryService(),
        _apiRegistry = apiRegistry ?? ApiRegistryService() {
    // App shells that want real push (currently just Android/Firebase)
    // inject their own PushNotificationHandler; anything else - including
    // the Windows build - gets the no-op default.
    _push = push ?? NoopPushNotificationHandler();
    _push.onNotificationTapped = _handlePushTap;
  }

  final List<ChatMessage> messages = [];
  final List<ApprovalRequest> pendingApprovals = [];
  List<AgentWorkflow> agents = [];
  List<ApiEntry> apiEntries = [];

  /// Feeds HudCircle's permanent radiating dot layer - one dot per agent
  /// (green = active, red = not), more agents means more dots.
  int get totalNodeCount => agents.length;
  int get onlineNodeCount => agents.where((a) => a.active).length;

  /// Feeds HudCircle's smaller inner blip layer - one per registered API,
  /// a plain presence indicator (not color-coded online/offline like the
  /// agent dots - that distinction already has its own dedicated screen,
  /// the API Manager).
  int get apiNodeCount => apiEntries.length;

  bool serverOnline = false;
  DateTime? lastAction;
  bool isListening = false;
  bool isSpeaking = false;
  bool isSending = false;
  bool voiceReady = false;
  bool voiceOnlyMode = false;

  /// Chat vs. full-conversation-list view toggle - lifted up from
  /// HomeScreen's local state so HudAppBar's header button (which lives in
  /// a sibling widget tree, not a HomeScreen descendant) can drive it too.
  bool showFullConversation = false;
  void toggleShowFullConversation() {
    showFullConversation = !showFullConversation;
    notifyListeners();
  }

  /// There is no nav bar and no manual switching - which of Command/Plan/
  /// Build is showing is driven entirely by what the user says or types
  /// (see ScreenIntentService), checked as a side effect at the top of
  /// submitMessage and of Plan/Build's own submit handlers. Always starts
  /// on Command; nothing here is persisted across launches.
  AppSurface currentSurface = AppSurface.command;

  void goToSurface(AppSurface surface) {
    if (currentSurface == surface) return;
    currentSurface = surface;
    notifyListeners();
  }

  String liveTranscript = '';

  /// Real-time mic input level (0-1) while [isListening], driving
  /// HudCircle's listening waveform - see VoiceService.startListening's
  /// onSoundLevelChange plumbing.
  double liveVolume = 0;

  /// Fixed intro lines for BootSequenceView, typed out 400ms apart. The
  /// final "All systems online" / error line isn't in this list - it's
  /// decided at runtime from the actual connection result, not typed as a
  /// scripted line regardless of whether the backend is reachable.
  static const List<String> bootLines = [
    'J.A.R.V.I.S — Just A Rather Very Intelligent System',
    'Initializing core systems...',
    'Connecting to agent network...',
    'Loading API registry...',
    'Calibrating sensors...',
  ];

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

  /// Same underlying state as [status], renamed for ReactorCore's own
  /// vocabulary: READY (cyan) / WORKING (yellow) / APPLIED (green) / ERROR
  /// (red) - the reactor core changes color directly from this, no
  /// separate status widget.
  CoreState get coreState {
    switch (status) {
      case AppStatus.actionNeeded:
        return CoreState.applied;
      case AppStatus.error:
        return CoreState.error;
      case AppStatus.busy:
        return CoreState.working;
      case AppStatus.normal:
        return CoreState.ready;
    }
  }

  /// Drives HudCircle's animation character (separate from [statusHudColor],
  /// which carries the blue/yellow/red/green tint). Listening/speaking take
  /// priority over everything else since they're the most physically
  /// immediate states - you're mid-conversation, not just waiting.
  HudMode get hudMode {
    if (isListening) return HudMode.listening;
    if (isSpeaking) return HudMode.speaking;
    if (_hasError) return HudMode.error;
    if (isSending || briefingLoading || _isToolRunning || networkScanning) {
      return HudMode.working;
    }
    return HudMode.idle;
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

  // Local network intelligence — devices known from the last scan/Supabase
  // load. "FULL CONTROL" arms n8n's identify workflow to research and wire
  // up support for unrecognized manufacturers immediately instead of only
  // notifying (see NetworkIntentService and network_registry_service.dart).
  List<NetworkDevice> knownDevices = [];
  bool networkScanning = false;
  bool networkFullControlEnabled = false;

  Future<void> _loadKnownDevices() async {
    try {
      knownDevices = await _networkRegistry.listDevices();
    } catch (e) {
      debugPrint('Failed to load known devices: $e');
    }
    notifyListeners();
  }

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
    unawaited(refreshApiEntries());
    unawaited(_loadKnownDevices());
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

  /// First-name hints for male TTS voices across the engines this app
  /// actually ships on (Android's Google/Samsung TTS, Windows SAPI/neural
  /// voices, iOS/macOS). A bare "male" tag is the exception, not the rule -
  /// most engines just give the voice a person's name, so without these the
  /// old heuristic silently never matched on real devices.
  static const List<String> _maleNameHints = [
    'male', 'george', 'ryan', 'daniel', 'arthur', 'brian', 'oliver', 'guy',
    'mark', 'david', 'james', 'thomas', 'william', 'henry', 'liam',
  ];

  bool looksJarvisLike(Map<String, String> v) => _isEnGb(v) && _looksMale(v);

  bool _isEnGb(Map<String, String> v) => _normalizedLocale(v) == 'en-gb';
  bool _isEnUs(Map<String, String> v) => _normalizedLocale(v) == 'en-us';

  bool _looksMale(Map<String, String> v) {
    final name = (v['name'] ?? '').toLowerCase();
    if (name.contains('female')) return false;
    return _maleNameHints.any(name.contains);
  }

  /// Best-effort pick of an on-device voice closest to the movie JARVIS:
  /// a calm, measured British-English male voice (Paul Bettany's read).
  /// System TTS engines can't clone that voice, so this is a cascade of
  /// "closest available" - GB male, then any GB, then US male (most
  /// devices at least have a male US voice even with no GB pack
  /// installed), then any male, then any English, then system default.
  Map<String, String>? _suggestJarvisVoice() {
    final gbMale = availableVoices.where((v) => _isEnGb(v) && _looksMale(v));
    if (gbMale.isNotEmpty) return gbMale.first;

    final anyGb = availableVoices.where(_isEnGb);
    if (anyGb.isNotEmpty) return anyGb.first;

    final usMale = availableVoices.where((v) => _isEnUs(v) && _looksMale(v));
    if (usMale.isNotEmpty) return usMale.first;

    final anyMale = availableVoices.where(_looksMale);
    if (anyMale.isNotEmpty) return anyMale.first;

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

  /// Set when a health check fails - BootSequenceView shows this verbatim
  /// if the connection hasn't come up after 15s. Cleared on the next
  /// successful check.
  String? lastConnectionError;

  Future<void> _refreshHealth() async {
    final error = await _api.checkHealthDetailed();
    serverOnline = error == null;
    lastConnectionError = error;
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

  /// APIs in the registry - the HUD Node Map's middle ring.
  Future<void> refreshApiEntries() async {
    try {
      apiEntries = await _apiRegistry.listApis();
    } catch (e) {
      debugPrint('Failed to fetch API registry entries: $e');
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

    // Screen switching is a pure navigation action, not a chat message -
    // "let's build something" should move to Build, not also get sent to
    // DeepSeek as something to reply to.
    final target = ScreenIntentService.detectTarget(trimmed);
    if (target != null) {
      goToSurface(target);
      return;
    }

    // "What's my day?" bypasses the general chat backend entirely - it goes
    // straight to the dedicated Briefing flow so the answer is the actual
    // structured briefing, not the chat agent's best guess at one.
    if (BriefingIntentService.looksLikeBriefingRequest(trimmed)) {
      briefingLoading = true;
      notifyListeners();
      try {
        requestedBriefing = await _briefing.requestBriefingNow();
      } catch (e) {
        _addMessage('Could not put your briefing together: $e', MessageSender.jarvis, isError: true);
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

    if (NetworkIntentService.looksLikeFullControlToggle(trimmed)) {
      networkFullControlEnabled = !networkFullControlEnabled;
      _addMessage(trimmed, MessageSender.user);
      _addMessage(
        networkFullControlEnabled
            ? "Full control armed — I'll automatically research and add "
                'support for any unrecognized device I find from now on.'
            : "Full control disarmed — unrecognized devices will just be "
                "logged, and I'll notify you instead of acting on them.",
        MessageSender.jarvis,
      );
      notifyListeners();
      return;
    }

    if (NetworkIntentService.looksLikeScanRequest(trimmed)) {
      await _scanNetwork(trimmed);
      return;
    }

    if (NetworkIntentService.looksLikeListDevicesRequest(trimmed)) {
      await _listDevices(trimmed);
      return;
    }

    final toggle = NetworkIntentService.extractToggleCommand(trimmed);
    if (toggle != null) {
      final device = _findDevice(toggle.$1);
      if (device != null) {
        await _controlDeviceToggle(trimmed, device, toggle.$2);
        return;
      }
    }

    final level = NetworkIntentService.extractLevelCommand(trimmed);
    if (level != null) {
      final device = _findDevice(level.$1);
      if (device != null) {
        await _controlDeviceLevel(trimmed, device, level.$2);
        return;
      }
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
      unawaited(HapticFeedback.heavyImpact());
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
      unawaited(HapticFeedback.heavyImpact());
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

  Future<void> _scanNetwork(String userText) async {
    _addMessage(userText, MessageSender.user);
    networkScanning = true;
    _isToolRunning = true;
    notifyListeners();

    try {
      final scanned = await _scanner.scan();
      if (scanned.isEmpty) {
        _addMessage("Scan complete — didn't find any devices on the network.", MessageSender.jarvis);
      } else {
        final previousMacs = knownDevices.map((d) => d.mac).whereType<String>().toSet();
        knownDevices = await _networkRegistry.identify(scanned, fullControl: networkFullControlEnabled);
        _addMessage(_summarizeScan(knownDevices), MessageSender.jarvis);
        await _notifyNewUnknownDevices(knownDevices, previousMacs);
      }
      _hasError = false;
    } catch (e) {
      _addMessage('Network scan failed: $e', MessageSender.jarvis, isError: true);
      _hasError = true;
    } finally {
      networkScanning = false;
      _isToolRunning = false;
      lastAction = DateTime.now();
      await _storage.setLastAction(lastAction!);
      notifyListeners();
    }
  }

  String _summarizeScan(List<NetworkDevice> devices) {
    final byProtocol = <DeviceProtocol, int>{};
    for (final d in devices) {
      byProtocol[d.protocol] = (byProtocol[d.protocol] ?? 0) + 1;
    }
    final parts = byProtocol.entries.map((e) => '${e.value} ${deviceProtocolToString(e.key)}').join(', ');
    return 'Scan complete — found ${devices.length} device${devices.length == 1 ? '' : 's'}: $parts.';
  }

  /// Alerts Paulo about newly-seen unrecognized devices — the n8n identify
  /// workflow can't reliably push notifications without knowing whatever
  /// Telegram/FCM setup is already in place, so this handles it client-side
  /// instead, the same way as every other Jarvis notification in this app.
  Future<void> _notifyNewUnknownDevices(List<NetworkDevice> devices, Set<String> previousMacs) async {
    final newUnknown = devices.where((d) =>
        d.protocol == DeviceProtocol.unknown &&
        d.manufacturer != null &&
        (d.mac == null || !previousMacs.contains(d.mac)));
    for (final device in newUnknown) {
      final body = 'Found a ${device.manufacturer} device — '
          '${networkFullControlEnabled ? "I'm researching support for it now." : "researched its API, tap to review."}';
      unawaited(_notifications.notify(title: 'Jarvis', body: body));
    }
  }

  Future<void> _listDevices(String userText) async {
    _addMessage(userText, MessageSender.user);
    notifyListeners();
    try {
      knownDevices = await _networkRegistry.listDevices();
      if (knownDevices.isEmpty) {
        _addMessage("No known devices yet — try 'scan my network' first.", MessageSender.jarvis);
      } else {
        final lines = knownDevices.map((d) {
          final label = d.manufacturer ?? deviceProtocolToString(d.protocol);
          return '- ${d.name} ($label)';
        }).join('\n');
        _addMessage('Known devices:\n$lines', MessageSender.jarvis);
      }
      _hasError = false;
    } catch (e) {
      _addMessage('Could not load your devices: $e', MessageSender.jarvis, isError: true);
      _hasError = true;
    } finally {
      notifyListeners();
    }
  }

  /// Best-effort match against a spoken/typed device query: exact or
  /// partial name match first, then manufacturer, then a protocol-family
  /// guess from common words ("lights", "tv", "plug") — since devices only
  /// have a friendly `name` once one's been set (e.g. via Supabase), this
  /// fallback is what makes voice commands usable before that happens.
  NetworkDevice? _findDevice(String query) {
    final q = query.toLowerCase().trim();
    for (final d in knownDevices) {
      if (d.name.toLowerCase() == q) return d;
    }
    for (final d in knownDevices) {
      if (d.name.toLowerCase().contains(q) || q.contains(d.name.toLowerCase())) return d;
    }
    for (final d in knownDevices) {
      final manufacturer = (d.manufacturer ?? '').toLowerCase();
      if (manufacturer.isNotEmpty && (manufacturer.contains(q) || q.contains(manufacturer))) return d;
    }
    if (q.contains('light') || q.contains('lamp')) {
      for (final d in knownDevices) {
        if (d.protocol == DeviceProtocol.hue || (d.protocol == DeviceProtocol.kasa && d.hasCapability('dim'))) {
          return d;
        }
      }
    }
    if (q.contains('tv') || q.contains('television')) {
      for (final d in knownDevices) {
        if (d.protocol == DeviceProtocol.cast || d.protocol == DeviceProtocol.samsungTv || d.protocol == DeviceProtocol.lgWebos) {
          return d;
        }
      }
    }
    if (q.contains('plug') || q.contains('switch') || q.contains('outlet')) {
      for (final d in knownDevices) {
        if (d.protocol == DeviceProtocol.kasa) return d;
      }
    }
    return null;
  }

  Future<void> _controlDeviceToggle(String userText, NetworkDevice device, bool turnOn) async {
    _addMessage(userText, MessageSender.user);
    isSending = true;
    notifyListeners();
    try {
      await _deviceControl.setOn(device, turnOn);
      _addMessage('${device.name} is now ${turnOn ? 'on' : 'off'}.', MessageSender.jarvis);
      _hasError = false;
    } on HueNotPairedException catch (e) {
      _addMessage(e.message, MessageSender.jarvis);
    } on UnimplementedProtocolException catch (e) {
      _addMessage(e.message, MessageSender.jarvis);
    } catch (e) {
      _addMessage('Could not control ${device.name}: $e', MessageSender.jarvis, isError: true);
      _hasError = true;
    } finally {
      isSending = false;
      notifyListeners();
    }
  }

  Future<void> _controlDeviceLevel(String userText, NetworkDevice device, int value) async {
    _addMessage(userText, MessageSender.user);
    final capability = device.hasCapability('dim')
        ? 'dim'
        : device.hasCapability('volume')
            ? 'volume'
            : null;
    if (capability == null) {
      _addMessage("${device.name} doesn't support a settable level.", MessageSender.jarvis);
      notifyListeners();
      return;
    }
    isSending = true;
    notifyListeners();
    try {
      await _deviceControl.setLevel(device, capability, value);
      _addMessage('${device.name} set to $value%.', MessageSender.jarvis);
      _hasError = false;
    } on UnimplementedProtocolException catch (e) {
      _addMessage(e.message, MessageSender.jarvis);
    } catch (e) {
      _addMessage('Could not control ${device.name}: $e', MessageSender.jarvis, isError: true);
      _hasError = true;
    } finally {
      isSending = false;
      notifyListeners();
    }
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
      // A cached hit (identical text sent recently - e.g. a hands-free
      // voice retrigger) resolves instantly instead of round-tripping to
      // n8n again; ApiService.sendCommand's own retry only covers a single
      // in-flight attempt failing, not a repeat of an already-answered one.
      final cached = await _storage.getCachedResponse(text);
      final reply = cached ?? await _api.sendCommand(text);
      if (cached == null) unawaited(_storage.cacheResponse(text, reply));
      _addMessage(reply, MessageSender.jarvis);
      _hasError = false;
      unawaited(_voice.speak(reply));
      if (!_isForeground) {
        unawaited(_notifications.notify(title: 'Jarvis', body: reply));
      }
    } catch (e) {
      final err = 'Error reaching Jarvis: $e';
      _addMessage(err, MessageSender.jarvis, isError: true);
      _hasError = true;
    } finally {
      isSending = false;
      _isToolRunning = false;
      lastAction = DateTime.now();
      await _storage.setLastAction(lastAction!);
      notifyListeners();
    }
  }

  void _addMessage(String text, MessageSender sender, {bool isError = false}) {
    messages.add(ChatMessage(
      id: _uuid.v4(),
      text: text,
      sender: sender,
      timestamp: DateTime.now(),
    ));
    unawaited(_storage.saveHistory(messages));
    notifyListeners();
    if (sender == MessageSender.jarvis) {
      unawaited(isError ? HapticFeedback.heavyImpact() : HapticFeedback.mediumImpact());
    }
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
    unawaited(HapticFeedback.lightImpact());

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
      onSoundLevelChange: (level) {
        // Raw range is roughly -2 to 10 (Android's onRmsChanged) - normalize
        // to 0-1 for HudCircle's waveform.
        liveVolume = ((level + 2) / 12).clamp(0.0, 1.0);
        notifyListeners();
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
    liveVolume = 0;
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

  /// Standalone press-to-talk for surfaces that aren't the main chat (Plan,
  /// Build) - returns the final transcript directly instead of routing
  /// through [submitMessage], since those surfaces send the text to their
  /// own endpoints (decompose/generate), not Main Chat. Deliberately
  /// separate from [startListening]/[_onListenFinished] rather than adding
  /// a branch there, so the well-tested main chat voice path is untouched.
  Future<String?> listenOnce() async {
    if (isListening) return null;
    if (!voiceReady) {
      voiceReady = await _voice.retryInit();
      notifyListeners();
      if (!voiceReady) return null;
    }
    final granted = await _voice.ensureMicPermission();
    if (!granted) return null;

    isListening = true;
    liveTranscript = '';
    notifyListeners();
    unawaited(HapticFeedback.lightImpact());

    final completer = Completer<String?>();
    await _voice.startListening(
      onResult: (text, isFinal) {
        liveTranscript = text;
        notifyListeners();
        if (isFinal && !completer.isCompleted) {
          isListening = false;
          liveVolume = 0;
          liveTranscript = '';
          notifyListeners();
          completer.complete(text.trim().isEmpty ? null : text);
        }
      },
      onSoundLevelChange: (level) {
        liveVolume = ((level + 2) / 12).clamp(0.0, 1.0);
        notifyListeners();
      },
    );
    return completer.future;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _healthTimer?.cancel();
    _api.dispose();
    _briefing.dispose();
    _scanner.dispose();
    _deviceControl.dispose();
    _networkRegistry.dispose();
    super.dispose();
  }
}
