import 'dart:math';

import 'package:flutter/material.dart';

import '../theme/hud_theme.dart';
import 'agent_workflow.dart';

/// An agent's per-node status dot color, shown on ReactorCore. AgentWorkflow
/// only carries a live/dead boolean today, not four-way health - green/grey
/// is what that data actually supports; yellow/red are real rendering
/// states the widget supports (per spec), just not yet driven by anything
/// live. Wire in a richer per-agent health signal to light those up.
enum AgentNodeStatus { green, yellow, red, grey }

extension AgentNodeStatusColor on AgentNodeStatus {
  Color get color {
    switch (this) {
      case AgentNodeStatus.green:
        return HudColors.success;
      case AgentNodeStatus.yellow:
        return HudColors.warning;
      case AgentNodeStatus.red:
        return HudColors.danger;
      case AgentNodeStatus.grey:
        return HudColors.textSecondary;
    }
  }
}

/// Deterministic per-node orbit shape, derived once from an agent's index so
/// the same agent always gets the same path (no reshuffling on rebuild) -
/// varied radii/eccentricity/tilt/speed/direction so 8-12 nodes read as
/// independent orbits, not one ring rotating in lockstep.
class OrbitalAgent {
  final AgentWorkflow workflow;
  final AgentNodeStatus status;
  final double semiMajorAxis; // 0-1, fraction of available orbit radius
  final double semiMinorAxis; // 0-1, always <= semiMajorAxis
  final double tilt; // radians, ellipse rotation
  final double baseAngle; // radians, starting position on the ellipse
  final double angularSpeed; // orbits per 60s loop
  final double pulseSpeed; // pulses per 60s loop along the connector line
  final double pulsePhase; // 0-1 starting offset

  OrbitalAgent._({
    required this.workflow,
    required this.status,
    required this.semiMajorAxis,
    required this.semiMinorAxis,
    required this.tilt,
    required this.baseAngle,
    required this.angularSpeed,
    required this.pulseSpeed,
    required this.pulsePhase,
  });

  factory OrbitalAgent.fromWorkflow(AgentWorkflow workflow, int index, int total) {
    // Cheap deterministic pseudo-random per index - same trick HudCircle's
    // node-link layer already used (sin() as a hash, not real randomness),
    // so orbit shape is stable across rebuilds without needing seeded state.
    double hash(double seed) => (sin(seed * 12.9898) + 1) / 2; // 0-1

    final major = 0.62 + hash(index * 3.1) * 0.34; // 0.62-0.96
    final eccentricity = 0.45 + hash(index * 5.7) * 0.5; // 0.45-0.95
    final direction = hash(index * 7.3) > 0.5 ? 1.0 : -1.0;

    return OrbitalAgent._(
      workflow: workflow,
      status: workflow.active ? AgentNodeStatus.green : AgentNodeStatus.grey,
      semiMajorAxis: major,
      semiMinorAxis: major * eccentricity,
      tilt: hash(index * 2.2) * pi,
      baseAngle: (index / total) * 2 * pi + hash(index * 9.1) * 0.6,
      angularSpeed: direction * (0.5 + hash(index * 4.4) * 0.5), // 0.5-1.0 orbits/loop
      pulseSpeed: 1.4 + hash(index * 6.6) * 1.6, // 1.4-3.0 pulses/loop
      pulsePhase: hash(index * 8.8),
    );
  }

  /// Builds the orbiting set from a live agent list, capped at [cap] - the
  /// spec calls for "8-12 agent nodes orbiting the core"; a real registry
  /// can hold more than that, and drawing all of them would turn the
  /// reactor into visual noise rather than a readable status display.
  static List<OrbitalAgent> fromWorkflows(List<AgentWorkflow> workflows, {int cap = 12}) {
    final shown = workflows.length > cap ? workflows.sublist(0, cap) : workflows;
    return [
      for (var i = 0; i < shown.length; i++) OrbitalAgent.fromWorkflow(shown[i], i, shown.length),
    ];
  }

  /// Node center position at loop-fraction [t] (0-1), within a circle of
  /// [orbitRadius] around [center].
  Offset positionAt(double t, Offset center, double orbitRadius) {
    final theta = baseAngle + t * angularSpeed * 2 * pi;
    final localX = semiMajorAxis * orbitRadius * cos(theta);
    final localY = semiMinorAxis * orbitRadius * sin(theta);
    final x = center.dx + localX * cos(tilt) - localY * sin(tilt);
    final y = center.dy + localX * sin(tilt) + localY * cos(tilt);
    return Offset(x, y);
  }
}
