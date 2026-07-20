import 'package:jarvis/services/briefing_intent_service.dart';

/// Detects user intents related to web search queries.
///
/// Similar to [BriefingIntentService], this service identifies when the user
/// wants to search the web (e.g., "search for X", "look up Y") and extracts
/// the search query. The actual search is performed server-side by the n8n
/// workflow's Tavily tool; this service only handles client-side intent
/// detection and routing.
class SearchIntentService {
  /// Regular expression patterns that indicate a web search intent.
  ///
  /// Patterns are ordered by specificity; the first match wins.
  static final List<RegExp> _searchPatterns = [
    RegExp(r'search\s+(?:for|the web\s+for)?\s*(.+)$', caseSensitive: false),
    RegExp(r'look\s+up\s+(.+)$', caseSensitive: false),
    RegExp(r'find\s+(?:information\s+about|details\s+on|out\s+about)?\s*(.+)$', caseSensitive: false),
    RegExp(r'google\s+(.+)$', caseSensitive: false),
    RegExp(r'what\s+is\s+(.+)$', caseSensitive: false),
    RegExp(r'who\s+is\s+(.+)$', caseSensitive: false),
    RegExp(r'how\s+(?:do|to|can|does)\s+(.+)$', caseSensitive: false),
    RegExp(r'when\s+(?:did|was|will|does)\s+(.+)$', caseSensitive: false),
    RegExp(r'where\s+(?:is|are|can|did|does)\s+(.+)$', caseSensitive: false),
    RegExp(r'why\s+(?:is|are|did|does|can)\s+(.+)$', caseSensitive: false),
    RegExp(r'can\s+you\s+(?:search\s+for|look\s+up|find)\s+(.+)$', caseSensitive: false),
  ];

  /// Checks if the given [text] contains a web search intent.
  ///
  /// Returns the extracted search query if a match is found, or `null` if no
  /// search intent is detected.
  static String? extractSearchQuery(String text) {
    if (text.isEmpty) return null;

    for (final pattern in _searchPatterns) {
      final match = pattern.firstMatch(text);
      if (match != null && match.groupCount >= 1) {
        final query = match.group(1)!.trim();
        if (query.isNotEmpty) {
          return query;
        }
      }
    }

    return null;
  }

  /// Returns `true` if the given [text] appears to be a web search request.
  static bool looksLikeSearchRequest(String text) {
    return extractSearchQuery(text) != null;
  }
}
