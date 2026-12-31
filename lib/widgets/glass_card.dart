import 'dart:ui';
import 'package:flutter/material.dart';
import '../utils/app_colors.dart';

/// Liquid-glass surface modeled after React Bits GlassSurface optics:
/// frosted backdrop blur, translucent vertical gradient, directional specular
/// rim lighting, subtle top inner gleam, and ambient shadow.
class GlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double borderRadius;
  final double blur;
  final bool enableBlur;
  final Color? color;
  final Gradient? gradient;
  final Border? border;
  final List<BoxShadow>? boxShadow;
  final VoidCallback? onTap;

  const GlassCard({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.borderRadius = 20.0,
    this.blur = 16.0,
    this.enableBlur = true,
    this.color,
    this.gradient,
    this.border,
    this.boxShadow,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final radius = BorderRadius.circular(borderRadius);

    final Gradient? effectiveGradient = gradient ??
        (color != null
            ? LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color.lerp(
                    color,
                    Colors.white,
                    isDark ? 0.04 : 0.14,
                  )!,
                  color!,
                ],
              )
            : LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: isDark
                    ? [
                        const Color(0xFF1D322A).withValues(alpha: 0.60),
                        const Color(0xFF12211C).withValues(alpha: 0.46),
                      ]
                    : [
                        Colors.white.withValues(alpha: 0.64),
                        const Color(0xFFEAF3EE).withValues(alpha: 0.44),
                      ],
              ));

    Widget inner = Padding(
      padding: padding ?? EdgeInsets.zero,
      child: child,
    );

    if (onTap != null) {
      inner = Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: inner,
        ),
      );
    }

    Widget surface = Container(
      decoration: BoxDecoration(
        borderRadius: radius,
        gradient: effectiveGradient,
        border: border ??
            Border.all(
              color: gradient != null
                  ? Colors.white.withValues(alpha: isDark ? 0.16 : 0.26)
                  : (isDark
                      ? Colors.white.withValues(alpha: 0.14)
                      : Colors.white.withValues(alpha: 0.84)),
              width: 1.0,
            ),
      ),
      child: inner,
    );

    if (enableBlur && blur > 0) {
      surface = ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: blur,
            sigmaY: blur,
            tileMode: TileMode.decal,
          ),
          child: surface,
        ),
      );
    } else {
      surface = ClipRRect(
        borderRadius: radius,
        child: surface,
      );
    }

    Widget content = RepaintBoundary(
      child: boxShadow != null && boxShadow!.isNotEmpty
          ? Container(
              decoration: BoxDecoration(
                borderRadius: radius,
                boxShadow: boxShadow,
              ),
              child: surface,
            )
          : surface,
    );

    if (margin != null) {
      content = Padding(
        padding: margin!,
        child: content,
      );
    }

    return content;
  }
}

/// Frosted Liquid-Glass modal bottom sheet wrapper matching React Bits GlassSurface.
class GlassModalSheet extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final BoxConstraints? constraints;
  final double borderRadius;
  final double blur;

  const GlassModalSheet({
    super.key,
    required this.child,
    this.padding,
    this.constraints,
    this.borderRadius = 28.0,
    this.blur = 24.0,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final radius = BorderRadius.vertical(top: Radius.circular(borderRadius));

    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: blur,
          sigmaY: blur,
          tileMode: TileMode.decal,
        ),
        child: Container(
          constraints: constraints,
          padding: padding,
          decoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.16)
                  : Colors.white.withValues(alpha: 0.86),
              width: 1.0,
            ),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: isDark
                  ? [
                      const Color(0xFF1B3028).withValues(alpha: 0.78),
                      const Color(0xFF0E1B16).withValues(alpha: 0.88),
                    ]
                  : [
                      AppColors.sheetSurface(false),
                      const Color(0xFFE3EFE9).withValues(alpha: 0.72),
                    ],
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}
