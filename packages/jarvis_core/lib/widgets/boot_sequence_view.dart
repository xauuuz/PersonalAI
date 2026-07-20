import 'dart:async';

import 'package:flutter/material.dart';

import '../models/hud_mode.dart';
import '../state/jarvis_controller.dart';
import '../theme/hud_theme.dart';
import 'hud_circle.dart';

/// Shown once at launch while the app connects: types out the intro lines
/// 400ms apart, then waits for the real health check to resolve. Success
/// pulses the circle bright green with "All systems online"; a genuine
/// failure only surfaces real error text after a full 15s, never before -
/// a slow but eventually-successful connection never shows an error at all.
/// Either way this is a transient screen, not a hard gate: it hands off to
/// [onComplete] whether the connection came up or not, same as the rest of
/// the app already tolerating an offline backend gracefully.
class BootSequenceView extends StatefulWidget {
  final JarvisController controller;
  final VoidCallback onComplete;

  const BootSequenceView({super.key, required this.controller, required this.onComplete});

  @override
  State<BootSequenceView> createState() => _BootSequenceViewState();
}

enum _BootPhase { typingLines, waitingForConnection, success, failed }

class _BootSequenceViewState extends State<BootSequenceView> {
  static const _lineDelay = Duration(milliseconds: 400);
  static const _connectionTimeout = Duration(seconds: 15);
  static const _finalLineHold = Duration(milliseconds: 1400);

  int _visibleLineCount = 0;
  _BootPhase _phase = _BootPhase.typingLines;
  Timer? _lineTimer;
  Timer? _timeoutTimer;
  bool _completed = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChanged);
    _revealNextLine();
    _timeoutTimer = Timer(_connectionTimeout, _onTimeout);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    _lineTimer?.cancel();
    _timeoutTimer?.cancel();
    super.dispose();
  }

  void _revealNextLine() {
    if (_visibleLineCount >= JarvisController.bootLines.length) {
      setState(() => _phase = _BootPhase.waitingForConnection);
      _checkConnection();
      return;
    }
    _lineTimer = Timer(_lineDelay, () {
      if (!mounted) return;
      setState(() => _visibleLineCount++);
      _revealNextLine();
    });
  }

  void _onControllerChanged() {
    if (_phase == _BootPhase.waitingForConnection) _checkConnection();
  }

  void _checkConnection() {
    if (widget.controller.serverOnline) _finish(_BootPhase.success);
  }

  void _onTimeout() {
    if (_phase == _BootPhase.waitingForConnection) _finish(_BootPhase.failed);
  }

  void _finish(_BootPhase phase) {
    if (_completed) return;
    _completed = true;
    setState(() => _phase = phase);
    Timer(_finalLineHold, () {
      if (mounted) widget.onComplete();
    });
  }

  String? get _finalLine {
    switch (_phase) {
      case _BootPhase.success:
        return 'All systems online. Good evening, Paulo.';
      case _BootPhase.failed:
        return widget.controller.lastConnectionError != null
            ? 'Connection failed: ${widget.controller.lastConnectionError}'
            : 'Connection failed: backend unreachable after 15s.';
      case _BootPhase.typingLines:
      case _BootPhase.waitingForConnection:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final mode = switch (_phase) {
      _BootPhase.success => HudMode.idle,
      _BootPhase.failed => HudMode.error,
      _ => HudMode.working,
    };
    final color = switch (_phase) {
      _BootPhase.success => HudColors.success,
      _BootPhase.failed => HudColors.danger,
      _ => HudColors.accentDim,
    };
    final finalLine = _finalLine;

    return Scaffold(
      backgroundColor: HudColors.background,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            HudCircle(mode: mode, color: color, size: 200),
            const SizedBox(height: 32),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < _visibleLineCount; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(
                        JarvisController.bootLines[i],
                        style: HudTextStyles.mono.copyWith(
                          color: i == 0 ? HudColors.accentBright : HudColors.textSecondary,
                        ),
                      ),
                    ),
                  if (finalLine != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        finalLine,
                        style: HudTextStyles.body.copyWith(
                          color: _phase == _BootPhase.failed ? HudColors.danger : HudColors.success,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
