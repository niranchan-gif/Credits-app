import 'package:flutter/material.dart';

class AppColors {
  // Primary Palette - Light Theme
  static const Color background = Color(0xFFF3F6F4); // Soft neutral sage-tinted canvas
  static const Color surface = Color(0xFFFFFFFF); // Crisp card white
  static const Color surfaceLight = Color(0xFFE7EFEA); // Soft tonal accent fill
  static const Color surfaceSubtle = Color(0xFFF5F8F6); // Inset / input fill
  static const Color cardBorderLight = Color(0xFFDCE5DF); // Subtle hairline border

  static const Color accent = Color(0xFF1F5E4B); // Primary Accent (Deep Forest Emerald)
  static const Color primary = accent; // Primary Accent Alias
  static const Color accentLight = Color(0xFF34A37E); // Readable Mint Emerald (dark mode primary)
  static const Color secondary = Color(0xFFC88D48); // Secondary Accent (Warm Bronze/Gold)
  static const Color highlight = Color(0xFFE3C992); // Highlight Gold

  // Text Colors (Light)
  static const Color textPrimary = Color(0xFF131C18); // Deep Charcoal Slate
  static const Color textSecondary = Color(0xFF4A5D54); // Balanced Cool-Sage Slate
  static const Color textTertiary = Color(0xFF6B7D74); // Accessible Muted Slate

  // Status Colors (Restrained, accessible)
  static const Color success = Color(0xFF1F6E50);
  static const Color successDark = Color(0xFF34D399);
  static const Color error = Color(0xFFB83A3A);
  static const Color errorDark = Color(0xFFF87171);
  static const Color warning = Color(0xFFB4690E);
  static const Color warningDark = Color(0xFFFBBF24);
  static const Color info = Color(0xFF3B6B8C);
  static const Color infoDark = Color(0xFF60A5FA);

  // Dark Theme Palette
  static const Color backgroundDark = Color(0xFF0E1513); // Deep Calm Obsidian-Pine
  static const Color surfaceDark = Color(0xFF17221E); // Elevated Slate-Pine Surface
  static const Color surfaceElevatedDark = Color(0xFF1F2D28); // Modal / Inset Dark Surface
  static const Color surfaceLightDark = Color(0xFF25352F); // Lighter muted surface
  static const Color cardBorderDark = Color(0xFF293B34); // Crisp dark card hairline border

  static const Color textPrimaryDark = Color(0xFFECF2EE); // Soft High-Contrast White
  static const Color textSecondaryDark = Color(0xFFA2B5AC); // Sage-Silver Secondary
  static const Color textTertiaryDark = Color(0xFF7D9187); // Muted Tertiary

  // Brand Identity Tokens
  static const Color brandBackground = Color(0xFF021711); // Deep Forest Emerald
  static const Color brandPrimary = Color(0xFF13A383); // Radiant Mint Emerald
  static const Color brandPrimaryDark = Color(0xFF063628); // Deep Brand Emerald
  static const Color brandGold = Color(0xFFDAA464); // Warm Brand Gold
  static const Color brandGoldLight = Color(0xFFFFDF73); // Specular Gold Highlight

  // Theme-aware surface and semantic helpers (100% Liquid Glass baseline)
  static Color canvasColor(bool isDark) =>
      isDark ? const Color(0xFF0A1410) : const Color(0xFFEAF1ED);

  static Color cardSurface(bool isDark) => isDark
      ? const Color(0xFF172721).withValues(alpha: 0.56)
      : Colors.white.withValues(alpha: 0.54);

  static Color glassSurface(bool isDark) => isDark
      ? const Color(0xFF15241E).withValues(alpha: 0.48)
      : Colors.white.withValues(alpha: 0.44);

  static Color sheetSurface(bool isDark) => isDark
      ? const Color(0xFF12211C).withValues(alpha: 0.80)
      : Colors.white.withValues(alpha: 0.78);

  static Color insetSurface(bool isDark) => isDark
      ? const Color(0xFF21362E).withValues(alpha: 0.52)
      : Colors.white.withValues(alpha: 0.40);

  static Color border(bool isDark) => isDark
      ? Colors.white.withValues(alpha: 0.16)
      : Colors.white.withValues(alpha: 0.74);

  static Color subtleBorder(bool isDark) => isDark
      ? Colors.white.withValues(alpha: 0.14)
      : Colors.white.withValues(alpha: 0.78);

  static Color primaryText(bool isDark) =>
      isDark ? textPrimaryDark : textPrimary;

  static Color secondaryText(bool isDark) =>
      isDark ? textSecondaryDark : textSecondary;

  static Color tertiaryText(bool isDark) =>
      isDark ? textTertiaryDark : textTertiary;

  static Color accentFor(bool isDark) => isDark ? accentLight : accent;
  static Color successFor(bool isDark) => isDark ? successDark : success;
  static Color errorFor(bool isDark) => isDark ? errorDark : error;
  static Color warningFor(bool isDark) => isDark ? warningDark : warning;
  static Color infoFor(bool isDark) => isDark ? infoDark : info;

  // Gradients (Restrained, crisp financial surfaces)
  static const LinearGradient brandGradient = LinearGradient(
    colors: [Color(0xFF13A383), Color(0xFF063628)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient goldGradient = LinearGradient(
    colors: [Color(0xFFFFDF73), Color(0xFFDAA464), Color(0xFF8A6327)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient primaryGradient = LinearGradient(
    colors: [Color(0xFF236652), Color(0xFF164336)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static LinearGradient get glassGreenGradient => LinearGradient(
        colors: [
          const Color(0xFF13A383).withValues(alpha: 0.25),
          const Color(0xFF063628).withValues(alpha: 0.35),
        ],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      );

  static const LinearGradient surfaceGradient = LinearGradient(
    colors: [Color(0xFFFFFFFF), Color(0xFFFFFFFF)],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
  );

  static const LinearGradient surfaceGradientDark = LinearGradient(
    colors: [Color(0xFF17221E), Color(0xFF17221E)],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
  );

  static const LinearGradient skyGradient = LinearGradient(
    colors: [Color(0xFFE7EFEA), Color(0xFFD5E4DC)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient heroCardGradient = LinearGradient(
    colors: [Color(0xFF236652), Color(0xFF164336)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}
