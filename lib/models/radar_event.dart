/// A social/founder/community event surfaced by the Events Discovery n8n
/// workflow for "Paulo's Radar". [recommended]/[recommendReason] are set
/// when Jarvis flagged this one as worth going to.
class RadarEvent {
  final String id;
  final String title;
  final String source;
  final String url;
  final DateTime? startTime;
  final String? location;
  final String category;
  final bool recommended;
  final String? recommendReason;

  RadarEvent({
    required this.id,
    required this.title,
    required this.source,
    required this.url,
    this.startTime,
    this.location,
    this.category = 'other',
    this.recommended = false,
    this.recommendReason,
  });

  factory RadarEvent.fromJson(Map<String, dynamic> json) => RadarEvent(
        id: (json['id'] ?? '').toString(),
        title: (json['title'] ?? 'Untitled event').toString(),
        source: (json['source'] ?? '').toString(),
        url: (json['url'] ?? '').toString(),
        startTime: json['startTime'] != null
            ? DateTime.tryParse(json['startTime'].toString())
            : null,
        location: (json['location'] as String?)?.trim().isEmpty ?? true
            ? null
            : json['location'] as String?,
        category: (json['category'] ?? 'other').toString(),
        recommended: json['recommended'] == true,
        recommendReason: json['recommendReason']?.toString(),
      );
}
