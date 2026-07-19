enum ApiCategory { llm, infrastructure, communication, media, automation }

ApiCategory apiCategoryFromString(String value) {
  switch (value) {
    case 'LLM':
      return ApiCategory.llm;
    case 'Infrastructure':
      return ApiCategory.infrastructure;
    case 'Communication':
      return ApiCategory.communication;
    case 'Media':
      return ApiCategory.media;
    default:
      return ApiCategory.automation;
  }
}

String apiCategoryToString(ApiCategory category) {
  switch (category) {
    case ApiCategory.llm:
      return 'LLM';
    case ApiCategory.infrastructure:
      return 'Infrastructure';
    case ApiCategory.communication:
      return 'Communication';
    case ApiCategory.media:
      return 'Media';
    case ApiCategory.automation:
      return 'Automation';
  }
}

/// A connected service in Jarvis's API registry. Never carries the actual
/// secret value - the registry (an n8n workflow) only ever returns
/// metadata; the real credential lives in n8n's own encrypted store.
class ApiEntry {
  final String name;
  final ApiCategory category;
  final String? testEndpoint;
  final String status;
  final DateTime? lastChecked;
  final bool connected;

  ApiEntry({
    required this.name,
    required this.category,
    required this.status,
    required this.connected,
    this.testEndpoint,
    this.lastChecked,
  });

  bool get isOnline => status == 'online';
  bool get isOffline => status == 'offline';

  factory ApiEntry.fromJson(Map<String, dynamic> json) => ApiEntry(
        name: (json['name'] ?? '').toString(),
        category: apiCategoryFromString((json['category'] ?? '').toString()),
        status: (json['status'] ?? 'untested').toString(),
        connected: json['connected'] == true,
        testEndpoint: json['testEndpoint']?.toString(),
        lastChecked: json['lastChecked'] != null
            ? DateTime.tryParse(json['lastChecked'].toString())
            : null,
      );
}
