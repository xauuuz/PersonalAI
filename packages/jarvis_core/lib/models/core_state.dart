import 'package:flutter/material.dart';

import '../theme/hud_theme.dart';

/// The reactor core's own state - it changes color to communicate this
/// directly, no separate status widget needed. Distinct from AppStatus
/// (busy/error/actionNeeded/normal) even though the mapping is 1:1 - these
/// names describe what the CORE is showing, not what the app is doing.
enum CoreState { ready, working, applied, error }

extension CoreStateColor on CoreState {
  Color get color {
    switch (this) {
      case CoreState.ready:
        return HudColors.accentBright; // cyan
      case CoreState.working:
        return HudColors.warning; // yellow
      case CoreState.applied:
        return HudColors.success; // green
      case CoreState.error:
        return HudColors.danger; // red
    }
  }
}
