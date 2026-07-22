/// One turn of the clarifying conversation Creator Mode has with the user
/// before it starts building - the response from `/jarvis-creator`.
///
/// `phase == 'ask'`: Jarvis has a follow-up question ([message]); nothing
/// else is populated. `phase == 'ready'`: Jarvis has enough context -
/// [message] is a short acknowledgement ("Got it. Building now."),
/// [summary] is the full build brief to hand to `BuildService.generate`,
/// and [modules] names which module chips (code/data/security) should fly
/// in around the cylinder for this build.
class CreatorConversationResult {
  final bool ready;
  final String message;
  final String summary;
  final List<String> modules;

  const CreatorConversationResult({
    required this.ready,
    required this.message,
    required this.summary,
    required this.modules,
  });

  factory CreatorConversationResult.fromJson(Map<String, dynamic> json) {
    final ready = json['phase'] == 'ready';
    final rawModules = json['modules'];
    final modules = rawModules is List
        ? rawModules.whereType<String>().where((m) => ['code', 'data', 'security'].contains(m)).toList()
        : <String>[];
    return CreatorConversationResult(
      ready: ready,
      message: (json['message'] ?? '').toString(),
      summary: (json['summary'] ?? '').toString(),
      modules: ready && modules.isEmpty ? const ['code'] : modules,
    );
  }
}
