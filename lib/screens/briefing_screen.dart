import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/briefing.dart';
import '../models/calendar_event.dart';
import '../models/job_match.dart';
import '../models/radar_event.dart';
import '../services/briefing_service.dart';
import '../state/jarvis_controller.dart';
import '../theme/hud_theme.dart';
import 'job_matches_screen.dart';

class BriefingScreen extends StatefulWidget {
  /// If provided, this briefing is shown immediately instead of fetching
  /// the last cron run - used by the "what's my day" on-demand trigger.
  final BriefingData? initial;

  const BriefingScreen({super.key, this.initial});

  @override
  State<BriefingScreen> createState() => _BriefingScreenState();
}

class _BriefingScreenState extends State<BriefingScreen> {
  final _service = BriefingService();
  BriefingData? _briefing;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.initial != null) {
      _briefing = widget.initial;
      _loading = false;
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    _service.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final briefing = await _service.getLatestBriefing();
      setState(() => _briefing = briefing);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('MORNING BRIEFING'),
        actions: [
          IconButton(
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh, color: HudColors.accent),
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: HudColors.accent),
      );
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Could not reach the briefing:\n$_error',
            style: HudTextStyles.mono,
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    final briefing = _briefing;
    if (briefing == null) {
      return Center(
        child: Text('No briefing yet.', style: HudTextStyles.mono),
      );
    }

    // n8n has no visibility into the client-side approval queue (it's
    // purely local, see JarvisController.pendingApprovals), so the server
    // always sends back an empty list here - the real ones are merged in
    // from the controller instead.
    final localApprovals = context
        .watch<JarvisController>()
        .pendingApprovals
        .map((r) => r.message);
    final pending = [...briefing.pendingApprovals, ...localApprovals];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          DateFormat('EEEE, MMMM d').format(briefing.generatedAt),
          style: HudTextStyles.label,
        ),
        const SizedBox(height: 6),
        Text(briefing.greeting, style: HudTextStyles.body),
        const SizedBox(height: 20),
        if (briefing.weather != null) ...[
          _WeatherCard(weather: briefing.weather!),
          const SizedBox(height: 20),
        ],
        _SectionHeader('SCHEDULE'),
        if (briefing.schedule.isEmpty)
          _EmptyLine('Nothing on the calendar.')
        else
          for (final event in briefing.schedule) _ScheduleCard(event: event),
        const SizedBox(height: 20),
        _SectionHeader('JOB MATCHES', trailing: briefing.jobs.isEmpty
            ? null
            : TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const JobMatchesScreen()),
                ),
                child: const Text('VIEW ALL'),
              )),
        if (briefing.jobs.isEmpty)
          _EmptyLine('No new matches today.')
        else
          for (final job in briefing.jobs.take(3)) _JobLine(job: job),
        const SizedBox(height: 20),
        _SectionHeader("PAULO'S RADAR"),
        if (briefing.radar.isEmpty)
          _EmptyLine('Nothing worth flagging today.')
        else
          for (final event in briefing.radar) _RadarLine(event: event),
        if (pending.isNotEmpty) ...[
          const SizedBox(height: 20),
          _SectionHeader('PENDING'),
          for (final item in pending) _EmptyLine(item),
        ],
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final Widget? trailing;
  const _SectionHeader(this.title, {this.trailing});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(title, style: HudTextStyles.label),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

class _EmptyLine extends StatelessWidget {
  final String text;
  const _EmptyLine(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(text, style: HudTextStyles.mono),
    );
  }
}

class _WeatherCard extends StatelessWidget {
  final WeatherSummary weather;
  const _WeatherCard({required this.weather});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: hudGlowDecoration(opacity: 0.3, glowRadius: 8),
      child: Row(
        children: [
          const Icon(Icons.cloud_outlined, color: HudColors.accent, size: 28),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(weather.conditionText, style: HudTextStyles.body),
                const SizedBox(height: 2),
                Text(
                  '${weather.tempMinC.round()}°-${weather.tempMaxC.round()}°C · '
                  '${weather.precipProbability}% rain',
                  style: HudTextStyles.mono,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ScheduleCard extends StatelessWidget {
  final CalendarEvent event;
  const _ScheduleCard({required this.event});

  @override
  Widget build(BuildContext context) {
    final time = event.allDay
        ? 'ALL DAY'
        : '${DateFormat.Hm().format(event.start)}-${DateFormat.Hm().format(event.end)}';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: hudGlowDecoration(opacity: 0.25, glowRadius: 6),
      child: Row(
        children: [
          SizedBox(
            width: 84,
            child: Text(time,
                style: HudTextStyles.mono.copyWith(color: HudColors.accentBright)),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(event.title, style: HudTextStyles.body),
                if (event.location != null)
                  Text(event.location!, style: HudTextStyles.mono),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _JobLine extends StatelessWidget {
  final JobMatch job;
  const _JobLine({required this.job});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${job.title} · ${job.company}', style: HudTextStyles.body),
          Text('${job.location} · ${job.source}', style: HudTextStyles.mono),
        ],
      ),
    );
  }
}

class _RadarLine extends StatelessWidget {
  final RadarEvent event;
  const _RadarLine({required this.event});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (event.recommended)
            const Padding(
              padding: EdgeInsets.only(right: 6, top: 2),
              child: Icon(Icons.star, color: HudColors.warning, size: 16),
            ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(event.title, style: HudTextStyles.body),
                Text(
                  [event.source, event.location].whereType<String>().join(' · '),
                  style: HudTextStyles.mono,
                ),
                if (event.recommended && event.recommendReason != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      event.recommendReason!,
                      style: HudTextStyles.mono.copyWith(color: HudColors.warning),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
