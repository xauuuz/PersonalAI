import 'calendar_event.dart';
import 'job_match.dart';
import 'radar_event.dart';

class WeatherSummary {
  final double tempMaxC;
  final double tempMinC;
  final int precipProbability;
  final String conditionText;

  WeatherSummary({
    required this.tempMaxC,
    required this.tempMinC,
    required this.precipProbability,
    required this.conditionText,
  });

  factory WeatherSummary.fromJson(Map<String, dynamic> json) =>
      WeatherSummary(
        tempMaxC: (json['tempMaxC'] as num?)?.toDouble() ?? 0,
        tempMinC: (json['tempMinC'] as num?)?.toDouble() ?? 0,
        precipProbability: (json['precipProbability'] as num?)?.toInt() ?? 0,
        conditionText: (json['conditionText'] ?? '').toString(),
      );
}

/// The full morning briefing, as returned by `GET /webhook/jarvis-briefing`
/// (either the last 07:30 run, or an on-demand one triggered by "what's my
/// day"). [greeting] is the one-line dry Jarvis summary DeepSeek writes;
/// the rest are the raw sections it summarized from.
class BriefingData {
  final DateTime generatedAt;
  final String greeting;
  final List<CalendarEvent> schedule;
  final List<JobMatch> jobs;
  final List<RadarEvent> radar;
  final WeatherSummary? weather;
  final List<String> pendingApprovals;

  BriefingData({
    required this.generatedAt,
    required this.greeting,
    required this.schedule,
    required this.jobs,
    required this.radar,
    this.weather,
    this.pendingApprovals = const [],
  });

  factory BriefingData.fromJson(Map<String, dynamic> json) => BriefingData(
        generatedAt: DateTime.tryParse((json['generatedAt'] ?? '').toString()) ??
            DateTime.now(),
        greeting: (json['greeting'] ?? '').toString(),
        schedule: ((json['schedule'] as List<dynamic>?) ?? [])
            .map((e) => CalendarEvent.fromJson(e as Map<String, dynamic>))
            .toList(),
        jobs: ((json['jobs'] as List<dynamic>?) ?? [])
            .map((e) => JobMatch.fromJson(e as Map<String, dynamic>))
            .toList(),
        radar: ((json['radar'] as List<dynamic>?) ?? [])
            .map((e) => RadarEvent.fromJson(e as Map<String, dynamic>))
            .toList(),
        weather: json['weather'] != null
            ? WeatherSummary.fromJson(json['weather'] as Map<String, dynamic>)
            : null,
        pendingApprovals: ((json['pendingApprovals'] as List<dynamic>?) ?? [])
            .map((e) => e.toString())
            .toList(),
      );
}
