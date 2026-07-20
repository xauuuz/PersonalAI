/// Utility to deduplicate web search results by normalizing titles
/// and collapsing duplicates into a single entry with a `sources` list.
///
/// Each input result is expected to be a Map with at least 'title' and 'url' keys.
/// The output list retains the order of first occurrence for each unique title.

/// Deduplicates a list of search result maps by normalized title.
///
/// Groups results whose titles match after lowercasing and trimming.
/// For each group, the first result is kept, and a 'sources' field is added
/// containing the unique domains (extracted from the 'url' field) of all
/// results in the group. If a group has only one result, no 'sources' field
/// is added.
List<Map<String, dynamic>> deduplicateSearchResults(
    List<Map<String, dynamic>> results) {
  final Map<String, List<Map<String, dynamic>>> groups = {};
  final List<String> order = [];

  for (final result in results) {
    final title = (result['title'] as String?)?.trim() ?? '';
    final normalized = title.toLowerCase();
    if (normalized.isEmpty) continue;

    if (!groups.containsKey(normalized)) {
      groups[normalized] = [];
      order.add(normalized);
    }
    groups[normalized]!.add(result);
  }

  final List<Map<String, dynamic>> deduplicated = [];
  for (final key in order) {
    final group = groups[key]!;
    final first = Map<String, dynamic>.from(group.first);
    if (group.length > 1) {
      final domains = group
          .map((r) => _extractDomain(r['url'] as String? ?? ''))
          .where((d) => d.isNotEmpty)
          .toSet()
          .toList();
      first['sources'] = domains;
    }
    deduplicated.add(first);
  }

  return deduplicated;
}

/// Extracts the domain from a URL string.
/// Returns empty string if parsing fails.
String _extractDomain(String url) {
  try {
    final uri = Uri.parse(url);
    final host = uri.host;
    // Remove leading 'www.' if present
    if (host.startsWith('www.')) {
      return host.substring(4);
    }
    return host;
  } catch (_) {
    return '';
  }
}
