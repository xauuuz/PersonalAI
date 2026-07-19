/// A single Google Calendar event, as returned by the `jarvis-calendar`
/// n8n webhook (today's and tomorrow's events only).
class CalendarEvent {
  final String id;
  final String title;
  final DateTime start;
  final DateTime end;
  final String? location;
  final bool allDay;

  CalendarEvent({
    required this.id,
    required this.title,
    required this.start,
    required this.end,
    this.location,
    this.allDay = false,
  });

  factory CalendarEvent.fromJson(Map<String, dynamic> json) => CalendarEvent(
        id: (json['id'] ?? '').toString(),
        title: (json['title'] ?? 'Untitled event').toString(),
        start: DateTime.tryParse((json['start'] ?? '').toString()) ??
            DateTime.now(),
        end: DateTime.tryParse((json['end'] ?? '').toString()) ??
            DateTime.now(),
        location: (json['location'] as String?)?.trim().isEmpty ?? true
            ? null
            : json['location'] as String?,
        allDay: json['allDay'] == true,
      );

  bool get isToday {
    final now = DateTime.now();
    return start.year == now.year &&
        start.month == now.month &&
        start.day == now.day;
  }
}
