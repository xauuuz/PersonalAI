import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/calendar_event.dart';
import '../services/briefing_service.dart';
import '../theme/hud_theme.dart';

/// Compact "today's schedule" node for the HUD dashboard. Self-contained -
/// fetches its own data and stays quiet (not a big error block) if the
/// calendar webhook isn't wired up yet, since that's expected until Google
/// Calendar OAuth is connected.
class CalendarTimelineNode extends StatefulWidget {
  const CalendarTimelineNode({super.key});

  @override
  State<CalendarTimelineNode> createState() => _CalendarTimelineNodeState();
}

class _CalendarTimelineNodeState extends State<CalendarTimelineNode> {
  final _service = BriefingService();
  List<CalendarEvent>? _events;
  bool _loading = true;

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
    try {
      final events = await _service.getSchedule();
      if (mounted) setState(() => _events = events);
    } catch (_) {
      if (mounted) setState(() => _events = null);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _refresh() {
    setState(() => _loading = true);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final events = _events;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      padding: const EdgeInsets.all(14),
      decoration: hudGlowDecoration(opacity: 0.25, glowRadius: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.event_note, color: HudColors.accent, size: 18),
              const SizedBox(width: 8),
              Text('TODAY', style: HudTextStyles.label),
              const Spacer(),
              if (_loading)
                const SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: HudColors.accent),
                )
              else
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  iconSize: 16,
                  onPressed: _refresh,
                  icon: const Icon(Icons.refresh, color: HudColors.accent),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (_loading)
            const SizedBox.shrink()
          else if (events == null)
            Text('Calendar not connected yet.', style: HudTextStyles.mono)
          else if (events.isEmpty)
            Text('Nothing on today.', style: HudTextStyles.mono)
          else
            for (final event in events.where((e) => e.isToday).take(4))
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    SizedBox(
                      width: 52,
                      child: Text(
                        event.allDay
                            ? 'ALL DAY'
                            : DateFormat.Hm().format(event.start),
                        style: HudTextStyles.mono
                            .copyWith(color: HudColors.accentBright),
                      ),
                    ),
                    Expanded(
                      child: Text(event.title,
                          style: HudTextStyles.body.copyWith(fontSize: 12),
                          overflow: TextOverflow.ellipsis),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}
