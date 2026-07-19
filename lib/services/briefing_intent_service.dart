/// Detects "what's my day/schedule" style requests client-side so they can
/// be routed straight to the dedicated Briefing flow instead of the
/// general-purpose chat backend — mirrors MusicService.extractPlayIntent's
/// approach to keyword-detected intents.
class BriefingIntentService {
  static final RegExp _pattern = RegExp(
    r"^(?:hey jarvis[,.]?\s*)?"
    r"(?:what'?s my (?:day|schedule)(?: looking like)?"
    r"|plan my day"
    r"|how'?s my day looking"
    r"|give me (?:my|the) (?:morning )?briefing"
    r"|brief me)"
    r"[.!?]?$",
    caseSensitive: false,
  );

  static bool looksLikeBriefingRequest(String text) =>
      _pattern.hasMatch(text.trim());
}
