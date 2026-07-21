import 'package:flutter/material.dart';

import '../theme/hud_theme.dart';

/// A short, unsolicited observation from the Creator Agent - Build's silent
/// thinking partner. Absent ([hasObservation] false) most of the time; when
/// present it's rendered as a pulse on the holo cylinder plus one line of
/// text, never a dialog or notification.
enum CreatorObservationType { architecture, bug, simplification, conflict, pattern }

class CreatorObservation {
  final bool hasObservation;
  final String observation;
  final CreatorObservationType type;

  const CreatorObservation({
    required this.hasObservation,
    required this.observation,
    required this.type,
  });

  factory CreatorObservation.fromJson(Map<String, dynamic> json) {
    return CreatorObservation(
      hasObservation: json['hasObservation'] == true,
      observation: (json['observation'] ?? '').toString(),
      type: CreatorObservationType.values.firstWhere(
        (t) => t.name == json['type'],
        orElse: () => CreatorObservationType.pattern,
      ),
    );
  }

  static const CreatorObservation none = CreatorObservation(
    hasObservation: false,
    observation: '',
    type: CreatorObservationType.pattern,
  );
}

extension CreatorObservationTypeColor on CreatorObservationType {
  Color get color {
    switch (this) {
      case CreatorObservationType.bug:
        return HudColors.danger;
      case CreatorObservationType.conflict:
        return HudColors.warning;
      case CreatorObservationType.architecture:
        return HudColors.violet;
      case CreatorObservationType.simplification:
      case CreatorObservationType.pattern:
        return HudColors.accentBright;
    }
  }
}
