import 'package:flutter/material.dart';
import '../utils/app_colors.dart';

/// High-performance static ambient background.
/// Provides a calm, restrained emerald/bronze radial glow over a cohesive
/// neutral canvas without CPU/GPU animation loops or full-screen blur overhead.
class GlassBackground extends StatelessWidget {
  final Widget child;

  const GlassBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = AppColors.canvasColor(isDark);

    return Stack(
      children: [
        // Ambient tonal base gradient so frosted glass visibly refracts depth
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: bgColor,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: isDark
                    ? const [
                        Color(0xFF08120E),
                        Color(0xFF0D1B16),
                        Color(0xFF0A1410),
                      ]
                    : const [
                        Color(0xFFF1F6F3),
                        Color(0xFFE3EEE8),
                        Color(0xFFECEFE8),
                      ],
              ),
            ),
          ),
        ),

        // Top Right Ambient Orb (Primary Emerald)
        Positioned(
          top: -90,
          right: -75,
          width: 360,
          height: 360,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    AppColors.brandPrimary
                        .withValues(alpha: isDark ? 0.24 : 0.18),
                    AppColors.brandPrimary
                        .withValues(alpha: isDark ? 0.08 : 0.10),
                    AppColors.brandPrimary.withValues(alpha: 0.0),
                  ],
                  stops: const [0.0, 0.52, 1.0],
                ),
              ),
            ),
          ),
        ),

        // Bottom Left Ambient Orb (Warm Bronze Accent)
        Positioned(
          bottom: -80,
          left: -90,
          width: 380,
          height: 380,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    AppColors.brandGold.withValues(alpha: isDark ? 0.18 : 0.12),
                    AppColors.brandGold.withValues(alpha: isDark ? 0.05 : 0.07),
                    AppColors.brandGold.withValues(alpha: 0.0),
                  ],
                  stops: const [0.0, 0.55, 1.0],
                ),
              ),
            ),
          ),
        ),

        // Mid-canvas cool mint-emerald glow
        Positioned(
          top: 230,
          left: -40,
          width: 320,
          height: 320,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    (isDark ? const Color(0xFF0E4A38) : const Color(0xFF7AD8BC))
                        .withValues(alpha: isDark ? 0.22 : 0.16),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
        ),

        // Lower-right soft seafoam highlight behind bottom bar & list cards
        Positioned(
          bottom: 130,
          right: -60,
          width: 280,
          height: 280,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    (isDark ? const Color(0xFF145240) : const Color(0xFF8FD9C2))
                        .withValues(alpha: isDark ? 0.16 : 0.20),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
        ),

        // App content
        Positioned.fill(child: child),
      ],
    );
  }
}
