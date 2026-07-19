import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/job_match.dart';
import '../services/briefing_service.dart';
import '../theme/hud_theme.dart';

class JobMatchesScreen extends StatefulWidget {
  const JobMatchesScreen({super.key});

  @override
  State<JobMatchesScreen> createState() => _JobMatchesScreenState();
}

class _JobMatchesScreenState extends State<JobMatchesScreen> {
  final _service = BriefingService();
  List<JobMatch> _jobs = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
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
      final jobs = await _service.getJobMatches();
      setState(() => _jobs = jobs);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      setState(() => _loading = false);
    }
  }

  void _save(JobMatch job) {
    _service.saveJob(job.id);
    setState(() => job.saved = true);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Saved ${job.title}.')));
  }

  void _dismiss(JobMatch job) {
    _service.dismissJob(job.id);
    setState(() => _jobs.removeWhere((j) => j.id == job.id));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('JOB MATCHES'),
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
            'Could not reach the job scout:\n$_error',
            style: HudTextStyles.mono,
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    if (_jobs.isEmpty) {
      return Center(
        child: Text('No open matches right now.', style: HudTextStyles.mono),
      );
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Text(
            'Swipe right to save, left to dismiss.',
            style: HudTextStyles.mono,
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: _jobs.length,
            itemBuilder: (context, index) {
              final job = _jobs[index];
              return Dismissible(
                key: ValueKey(job.id),
                background: _swipeBackground(
                  color: HudColors.success,
                  icon: Icons.bookmark_added,
                  alignment: Alignment.centerLeft,
                ),
                secondaryBackground: _swipeBackground(
                  color: HudColors.danger,
                  icon: Icons.close,
                  alignment: Alignment.centerRight,
                ),
                confirmDismiss: (direction) async {
                  if (direction == DismissDirection.startToEnd) {
                    _save(job);
                    return false; // keep it in the list, just marked saved
                  }
                  return true;
                },
                onDismissed: (_) => _dismiss(job),
                child: _JobCard(job: job),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _swipeBackground({
    required Color color,
    required IconData icon,
    required Alignment alignment,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      alignment: alignment,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Icon(icon, color: color),
    );
  }
}

class _JobCard extends StatelessWidget {
  final JobMatch job;
  const _JobCard({required this.job});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: hudGlowDecoration(
        color: job.saved ? HudColors.success : HudColors.accent,
        opacity: 0.3,
        glowRadius: 6,
      ),
      child: InkWell(
        onTap: job.url.isEmpty
            ? null
            : () => launchUrl(Uri.parse(job.url),
                mode: LaunchMode.externalApplication),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(job.title, style: HudTextStyles.body),
                ),
                if (job.saved)
                  const Icon(Icons.bookmark, color: HudColors.success, size: 18),
              ],
            ),
            const SizedBox(height: 4),
            Text(job.company, style: HudTextStyles.mono.copyWith(color: HudColors.accentBright)),
            const SizedBox(height: 2),
            Text(
              [job.location, job.source, job.salary]
                  .where((s) => s != null && s.isNotEmpty)
                  .join(' · '),
              style: HudTextStyles.mono,
            ),
          ],
        ),
      ),
    );
  }
}
