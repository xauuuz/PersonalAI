import 'package:flutter/material.dart';

/// Central HUD color + style tokens, Iron-Man inspired: deep navy/black
/// background with glowing cyan accents.
class HudColors {
  static const background = Color(0xFF080A0E);
  static const surface = Color(0xFF0E131B);
  static const surfaceElevated = Color(0xFF141B26);
  static const accent = Color(0xFF00AAFF);
  static const accentDim = Color(0xFF0077B3);
  static const accentBright = Color(0xFF6FE0FF);
  static const danger = Color(0xFFFF3B4E);
  static const warning = Color(0xFFFFB020);
  static const success = Color(0xFF2EE6A6);
  static const violet = Color(0xFFA48CFF);
  static const textPrimary = Color(0xFFE6F6FF);
  static const textSecondary = Color(0xFF7FA8C2);
  static const border = Color(0xFF1C2733);
}

class HudTextStyles {
  static const hudFontFamily = 'RobotoMono';

  static const TextStyle label = TextStyle(
    fontFamily: hudFontFamily,
    fontSize: 11,
    letterSpacing: 2.2,
    fontWeight: FontWeight.w600,
    color: HudColors.textSecondary,
  );

  static const TextStyle title = TextStyle(
    fontFamily: hudFontFamily,
    fontSize: 20,
    letterSpacing: 3,
    fontWeight: FontWeight.w700,
    color: HudColors.accentBright,
  );

  static const TextStyle body = TextStyle(
    fontFamily: hudFontFamily,
    fontSize: 14,
    height: 1.4,
    color: HudColors.textPrimary,
  );

  static const TextStyle mono = TextStyle(
    fontFamily: hudFontFamily,
    fontSize: 12,
    color: HudColors.textSecondary,
    letterSpacing: 0.5,
  );
}

ThemeData buildHudTheme() {
  final base = ThemeData.dark(useMaterial3: true);
  return base.copyWith(
    scaffoldBackgroundColor: HudColors.background,
    colorScheme: base.colorScheme.copyWith(
      primary: HudColors.accent,
      secondary: HudColors.accentBright,
      surface: HudColors.surface,
      error: HudColors.danger,
    ),
    textTheme: base.textTheme.apply(
      fontFamily: HudTextStyles.hudFontFamily,
      bodyColor: HudColors.textPrimary,
      displayColor: HudColors.textPrimary,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: HudColors.background,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: HudTextStyles.title,
    ),
    dividerColor: HudColors.border,
  );
}

/// Reusable glow decoration for HUD panels/buttons.
BoxDecoration hudGlowDecoration({
  Color color = HudColors.accent,
  double glowRadius = 18,
  double opacity = 0.55,
  double borderRadius = 14,
  double borderWidth = 1,
}) {
  return BoxDecoration(
    color: HudColors.surface,
    borderRadius: BorderRadius.circular(borderRadius),
    border: Border.all(color: color.withValues(alpha: opacity), width: borderWidth),
    boxShadow: [
      BoxShadow(
        color: color.withValues(alpha: 0.35),
        blurRadius: glowRadius,
        spreadRadius: 0.5,
      ),
    ],
  );
}
