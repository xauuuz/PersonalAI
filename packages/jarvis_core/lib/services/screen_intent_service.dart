import '../models/app_surface.dart';

/// Client-side detector for the phrases that move between Command/Plan/
/// Build - there is no nav bar, so this substring-matcher is the only way
/// to switch surfaces. Checked at the top of Command's submitMessage and
/// of Plan/Build's own submit handlers, before any of their normal
/// (chat/generate) handling runs.
class ScreenIntentService {
  static const List<String> _buildKeywords = [
    'build me', 'build a', 'build an', "let's build", 'lets build',
    'build something', 'build this', 'i want to build', 'create a',
    'create an', 'create me', "let's create", 'lets create',
    'i want to create', 'make me a', 'make an app', 'make a screen',
    'creator mode', 'new feature', 'new screen', 'new app',
  ];

  static const List<String> _planKeywords = [
    'show my plan', 'show plan', 'my plan', "let's plan", 'lets plan',
    'plan a workflow', 'plan an app', 'plan an automation', 'plan out',
    'design a workflow', 'design an app', 'workflow builder',
    'new workflow', 'new automation', 'automate',
  ];

  // Deliberately compound phrases ("agent" + "network"/"survival"), never
  // bare "network" - that word alone is already claimed by
  // NetworkIntentService's LAN-device commands ("scan my network",
  // "what's on my network"), which run later in
  // JarvisController.submitMessage. A bare substring match here would
  // hijack those before they ever reach that check.
  static const List<String> _networkKeywords = [
    'agent network', 'the agent network', 'show agent network',
    'show the agent network', 'network dashboard', 'survival agent',
    'survival dashboard', 'agent dashboard', 'show me the agents',
    'agent status', "let's check the agents", 'network screen',
  ];

  static const List<String> _backPhrases = [
    'go back', 'take me back', 'back to command', 'return to command',
    'exit build', 'exit plan', 'exit network', 'close build', 'close plan',
    'close network', 'cancel build', 'cancel plan', 'cancel network',
  ];

  static bool looksLikeBuildRequest(String text) {
    final lower = text.toLowerCase();
    return _buildKeywords.any(lower.contains);
  }

  static bool looksLikePlanRequest(String text) {
    final lower = text.toLowerCase();
    return _planKeywords.any(lower.contains);
  }

  static bool looksLikeNetworkRequest(String text) {
    final lower = text.toLowerCase();
    return _networkKeywords.any(lower.contains);
  }

  /// Bare "command" (or "command screen"/"command mode") counts too, per
  /// spec - but only as the whole message, not a substring, since
  /// "command" alone is common enough in ordinary sentences ("what
  /// commands do you support?") that a substring match would misfire.
  static bool looksLikeBackToCommand(String text) {
    final lower = text.toLowerCase().trim();
    if (lower == 'command' || lower == 'command screen' || lower == 'command mode') return true;
    return _backPhrases.any(lower.contains);
  }

  /// Which surface, if any, [text] is asking to switch to. Checked in this
  /// order - back first, since it's the most explicit, unambiguous intent.
  static AppSurface? detectTarget(String text) {
    if (looksLikeBackToCommand(text)) return AppSurface.command;
    if (looksLikeBuildRequest(text)) return AppSurface.build;
    if (looksLikePlanRequest(text)) return AppSurface.plan;
    if (looksLikeNetworkRequest(text)) return AppSurface.network;
    return null;
  }
}
