import 'package:flutter/material.dart';
import 'glass_card.dart';

/// Shared elevated Liquid Glass card container used across reports, settings,
/// forms, and secondary ledger screens.
class PremiumCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final Color? color;
  final double? borderRadius;
  final List<BoxShadow>? boxShadow;
  final Gradient? gradient;
  final Border? border;
  final VoidCallback? onTap;

  const PremiumCard({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.color,
    this.borderRadius,
    this.boxShadow,
    this.gradient,
    this.border,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      padding: padding ?? const EdgeInsets.all(20),
      margin: margin,
      borderRadius: borderRadius ?? 20.0,
      blur: 14.0,
      enableBlur: true,
      color: color,
      gradient: gradient,
      border: border,
      boxShadow: boxShadow,
      onTap: onTap,
      child: child,
    );
  }
}
