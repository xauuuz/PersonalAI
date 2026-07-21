/// Detects a request to build or plan something, regardless of exact
/// phrasing - "in any way, context of conversation" per the request that
/// added this. A generous substring match, not full NLU: broader than
/// SelfUpdateService.looksLikeUpdateRequest (which is scoped to "change
/// THIS app specifically"), since Plan/Build cover building/planning
/// anything, not just JARVIS's own code.
class CreatorModeIntentService {
  static const List<String> _keywords = [
    'build me',
    'build a',
    'build an',
    "let's build",
    'lets build',
    'i want to build',
    'create a',
    'create an',
    'create me',
    "let's create",
    'lets create',
    'i want to create',
    'make me a',
    'make an app',
    'make a screen',
    'design a workflow',
    'design an app',
    'plan a workflow',
    'plan an app',
    'plan out',
    'workflow builder',
    'creator mode',
    'automate',
    'new workflow',
    'new automation',
    'new feature',
    'new screen',
  ];

  /// Whether [text] reads like a request to build or plan something -
  /// unlocking the Plan/Build tabs is the caller's decision, this only
  /// detects the intent.
  static bool looksLikeBuildOrPlanRequest(String text) {
    final lower = text.toLowerCase();
    return _keywords.any(lower.contains);
  }
}
