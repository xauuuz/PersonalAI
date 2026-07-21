import 'package:flutter/material.dart';

import '../theme/hud_theme.dart';

/// A workflow step in Plan's node builder. Colors match the design
/// reference image (J__MARK_1.pptx, slide 4) - note this disagrees with an
/// accompanying text spec that said trigger=blue/agent=cyan/output=green;
/// the image is the more precise, deliberately-designed reference, so it
/// wins here. Flag if this guessed wrong.
enum PlanNodeType { trigger, agent, action, output }

extension PlanNodeTypeStyle on PlanNodeType {
  Color get color {
    switch (this) {
      case PlanNodeType.trigger:
        return HudColors.accentBright;
      case PlanNodeType.agent:
        return HudColors.success;
      case PlanNodeType.action:
        return HudColors.warning;
      case PlanNodeType.output:
        return HudColors.violet;
    }
  }

  IconData get icon {
    switch (this) {
      case PlanNodeType.trigger:
        return Icons.bolt;
      case PlanNodeType.agent:
        return Icons.smart_toy_outlined;
      case PlanNodeType.action:
        return Icons.bar_chart;
      case PlanNodeType.output:
        return Icons.campaign_outlined;
    }
  }

  String get label => name.toUpperCase();

  static PlanNodeType fromString(String s) {
    return PlanNodeType.values.firstWhere(
      (t) => t.name == s,
      orElse: () => PlanNodeType.action,
    );
  }
}

class PlanNode {
  final String id;
  PlanNodeType type;
  String title;
  String subtitle;

  PlanNode({
    required this.id,
    required this.type,
    required this.title,
    required this.subtitle,
  });

  factory PlanNode.fromJson(Map<String, dynamic> json, String id) => PlanNode(
        id: id,
        type: PlanNodeTypeStyle.fromString((json['type'] ?? 'action').toString()),
        title: (json['title'] ?? 'Untitled step').toString(),
        subtitle: (json['subtitle'] ?? '').toString(),
      );

  Map<String, dynamic> toJson() => {
        'type': type.name,
        'title': title,
        'subtitle': subtitle,
      };
}
