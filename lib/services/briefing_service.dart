import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/briefing.dart';
import '../models/calendar_event.dart';
import '../models/job_match.dart';
import '../models/radar_event.dart';
import 'storage_service.dart';

/// Talks to the calendar, job scout, events discovery, and morning briefing
/// n8n workflows. All four share the same webhook base as the rest of the
/// app - see ApiService.baseUrl.
class BriefingService {
  static const String _base = 'http://63.250.60.211:5678/webhook';

  final http.Client _client;
  final StorageService _storage;

  BriefingService({http.Client? client, StorageService? storage})
      : _client = client ?? http.Client(),
        _storage = storage ?? StorageService();

  Future<List<CalendarEvent>> getSchedule() async {
    final res = await _client
        .get(Uri.parse('$_base/jarvis-calendar'))
        .timeout(const Duration(seconds: 15));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw BriefingException('Calendar returned ${res.statusCode}');
    }
    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    final events = (decoded['events'] as List<dynamic>? ?? []);
    return events
        .map((e) => CalendarEvent.fromJson(e as Map<String, dynamic>))
        .toList()
      ..sort((a, b) => a.start.compareTo(b.start));
  }

  /// Applies the locally-remembered save/dismiss decisions (see
  /// StorageService) on top of whatever the scout returns - dismissed
  /// listings are dropped, saved ones are flagged.
  Future<List<JobMatch>> getJobMatches() async {
    final res = await _client
        .get(Uri.parse('$_base/jarvis-jobs'))
        .timeout(const Duration(seconds: 20));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw BriefingException('Job scout returned ${res.statusCode}');
    }
    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    final raw = (decoded['jobs'] as List<dynamic>? ?? []);
    final saved = await _storage.getSavedJobIds();
    final dismissed = await _storage.getDismissedJobIds();
    return raw
        .map((e) => JobMatch.fromJson(e as Map<String, dynamic>))
        .where((j) => !dismissed.contains(j.id))
        .map((j) => j..saved = saved.contains(j.id))
        .toList();
  }

  Future<void> saveJob(String id) => _storage.markJobSaved(id);
  Future<void> dismissJob(String id) => _storage.markJobDismissed(id);

  Future<List<RadarEvent>> getRadar() async {
    final res = await _client
        .get(Uri.parse('$_base/jarvis-radar'))
        .timeout(const Duration(seconds: 20));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw BriefingException('Events discovery returned ${res.statusCode}');
    }
    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    final events = (decoded['events'] as List<dynamic>? ?? []);
    return events
        .map((e) => RadarEvent.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// The last briefing the 07:30 cron generated.
  Future<BriefingData> getLatestBriefing() async {
    final res = await _client
        .get(Uri.parse('$_base/jarvis-briefing'))
        .timeout(const Duration(seconds: 15));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw BriefingException('Briefing returned ${res.statusCode}');
    }
    return BriefingData.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  /// Triggers a fresh briefing on demand - used by the "what's my day"
  /// voice/text command instead of waiting for the 07:30 cron.
  Future<BriefingData> requestBriefingNow() async {
    final res = await _client
        .post(Uri.parse('$_base/jarvis-briefing/now'))
        .timeout(const Duration(seconds: 30));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw BriefingException('Briefing returned ${res.statusCode}');
    }
    return BriefingData.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  void dispose() => _client.close();
}

class BriefingException implements Exception {
  final String message;
  BriefingException(this.message);

  @override
  String toString() => message;
}
