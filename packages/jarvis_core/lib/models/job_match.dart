/// A job listing surfaced by the Job Scout n8n workflow. Salary is rarely
/// present in source data (most feeds/scrapes don't expose it) - treat
/// [salary] as a bonus field, not something to build UI around requiring.
class JobMatch {
  final String id;
  final String title;
  final String company;
  final String location;
  final String url;
  final String source;
  final DateTime? postedAt;
  final String? salary;
  bool saved;
  bool dismissed;

  JobMatch({
    required this.id,
    required this.title,
    required this.company,
    required this.location,
    required this.url,
    required this.source,
    this.postedAt,
    this.salary,
    this.saved = false,
    this.dismissed = false,
  });

  factory JobMatch.fromJson(Map<String, dynamic> json) => JobMatch(
        id: (json['id'] ?? '').toString(),
        title: (json['title'] ?? 'Untitled role').toString(),
        company: (json['company'] ?? 'Unknown company').toString(),
        location: (json['location'] ?? '').toString(),
        url: (json['url'] ?? '').toString(),
        source: (json['source'] ?? '').toString(),
        postedAt: json['postedAt'] != null
            ? DateTime.tryParse(json['postedAt'].toString())
            : null,
        salary: (json['salary'] as String?)?.trim().isEmpty ?? true
            ? null
            : json['salary'] as String?,
        saved: json['saved'] == true,
        dismissed: json['dismissed'] == true,
      );
}
