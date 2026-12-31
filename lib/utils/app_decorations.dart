import 'package:flutter/material.dart';
import 'app_colors.dart';

class AppDecorations {
  /// Restrained liquid-glass card decoration with specular hairline border and soft ambient shadow.
  static BoxDecoration premiumCard(bool isDark) {
    return BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: isDark
            ? [
                const Color(0xFF1D322A).withValues(alpha: 0.60),
                const Color(0xFF12211C).withValues(alpha: 0.48),
              ]
            : [
                Colors.white.withValues(alpha: 0.64),
                const Color(0xFFEAF3EE).withValues(alpha: 0.46),
              ],
      ),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(
        color: AppColors.subtleBorder(isDark),
        width: 1,
      ),
      boxShadow: isDark
          ? [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.28),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ]
          : [
              BoxShadow(
                color: const Color(0xFF0F241D).withValues(alpha: 0.055),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
    );
  }

  /// Soft glass elevation for list items and compact rows.
  static BoxDecoration subtleShadowCard(bool isDark) {
    return BoxDecoration(
      color: AppColors.cardSurface(isDark),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(
        color: AppColors.subtleBorder(isDark),
        width: 1,
      ),
      boxShadow: isDark
          ? [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.22),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ]
          : [
              BoxShadow(
                color: const Color(0xFF0F241D).withValues(alpha: 0.04),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
    );
  }

  /// Hero financial card with restrained specular border and soft emerald glow.
  static BoxDecoration heroCard(bool isDark) {
    return BoxDecoration(
      gradient: AppColors.heroCardGradient,
      borderRadius: BorderRadius.circular(24),
      border: Border.all(
        color: Colors.white.withValues(alpha: isDark ? 0.14 : 0.22),
        width: 1,
      ),
      boxShadow: [
        BoxShadow(
          color: AppColors.accent.withValues(alpha: isDark ? 0.30 : 0.20),
          blurRadius: 20,
          offset: const Offset(0, 8),
        ),
      ],
    );
  }
}
