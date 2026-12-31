import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import '../utils/app_colors.dart';
import '../utils/app_typography.dart';

/// Descriptor for an item inside [SlidingGlassPillBar].
class SlidingGlassPillItem {
  final IconData? icon;
  final String label;
  final String? badgeText;

  const SlidingGlassPillItem({
    this.icon,
    required this.label,
    this.badgeText,
  });
}

/// Reusable liquid-glass sliding pill bar matching the repo's original
/// water-drop glass aesthetic, supporting both tap and horizontal drag.
class SlidingGlassPillBar extends StatefulWidget {
  final List<SlidingGlassPillItem> items;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final double height;
  final double borderRadius;
  final double blur;
  final EdgeInsetsGeometry? margin;
  final EdgeInsetsGeometry trackPadding;
  final Color? trackColor;
  final Color? trackBorderColor;
  final Color? pillColor;
  final Color? pillBorderColor;
  final Color? activeColor;
  final Color? inactiveColor;
  final double badgeFontSize;
  final double labelFontSize;
  final bool isEmeraldTrack;

  const SlidingGlassPillBar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onChanged,
    this.height = 60,
    this.borderRadius = 28,
    this.blur = 25,
    this.margin,
    this.trackPadding = const EdgeInsets.all(6),
    this.trackColor,
    this.trackBorderColor,
    this.pillColor,
    this.pillBorderColor,
    this.activeColor,
    this.inactiveColor,
    this.badgeFontSize = 14.5,
    this.labelFontSize = 11.0,
    this.isEmeraldTrack = false,
  });

  @override
  State<SlidingGlassPillBar> createState() => _SlidingGlassPillBarState();
}

class _SlidingGlassPillBarState extends State<SlidingGlassPillBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late double _pillPos;
  bool _isDragging = false;
  double _dragStartPillPos = 0.0;

  @override
  void initState() {
    super.initState();
    _pillPos = widget.selectedIndex.toDouble();
    _controller = AnimationController.unbounded(vsync: this)
      ..addListener(() {
        if (mounted) {
          setState(() {
            _pillPos = _controller.value.clamp(
              0.0,
              (widget.items.length - 1).toDouble(),
            );
          });
        }
      });
  }

  @override
  void didUpdateWidget(SlidingGlassPillBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isDragging && widget.selectedIndex != oldWidget.selectedIndex) {
      _snapToIndex(widget.selectedIndex);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _snapToIndex(int index, {double velocity = 0.0}) {
    final target = index.toDouble().clamp(0.0, (widget.items.length - 1).toDouble());
    final disableAnim = MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    if (disableAnim) {
      _controller.stop();
      setState(() => _pillPos = target);
      return;
    }

    const spring = SpringDescription(
      mass: 1.0,
      stiffness: 420.0,
      damping: 41.0,
    );
    final simulation = SpringSimulation(
      spring,
      _pillPos,
      target,
      velocity,
      tolerance: const Tolerance(distance: 0.001, velocity: 0.001),
    );
    _controller.animateWith(simulation).whenCompleteOrCancel(() {
      if (mounted && !_isDragging) {
        setState(() => _pillPos = target);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final count = widget.items.length;

    final trackColor = widget.trackColor ??
        (widget.isEmeraldTrack
            ? AppColors.accent.withValues(alpha: 0.95)
            : (isDark
                ? Colors.black.withValues(alpha: 0.25)
                : Colors.white.withValues(alpha: 0.35)));

    final trackBorder = widget.trackBorderColor ??
        (widget.isEmeraldTrack
            ? Colors.white.withValues(alpha: 0.20)
            : (isDark
                ? Colors.white.withValues(alpha: 0.12)
                : Colors.white.withValues(alpha: 0.55)));

    final activeColor = widget.activeColor ??
        (widget.isEmeraldTrack ? Colors.white : AppColors.accent);

    final inactiveColor = widget.inactiveColor ??
        (widget.isEmeraldTrack
            ? Colors.white.withValues(alpha: 0.65)
            : theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.72));

    final pillRadius = (widget.borderRadius - 5).clamp(10.0, 34.0);

    Widget bar = RepaintBoundary(
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(widget.borderRadius),
          boxShadow: [
            BoxShadow(
              color: isDark
                  ? Colors.black.withValues(alpha: 0.35)
                  : const Color(0xFF0F172A).withValues(alpha: 0.08),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(widget.borderRadius),
          child: BackdropFilter(
            filter: ImageFilter.blur(
              sigmaX: widget.blur,
              sigmaY: widget.blur,
              tileMode: TileMode.decal,
            ),
            child: Container(
              height: widget.height,
              padding: widget.trackPadding,
              decoration: BoxDecoration(
                color: trackColor,
                borderRadius: BorderRadius.circular(widget.borderRadius),
                border: Border.all(color: trackBorder, width: 1.0),
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final itemWidth = constraints.maxWidth / count;

                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onHorizontalDragStart: (details) {
                      _controller.stop();
                      _isDragging = true;
                      _dragStartPillPos = _pillPos;
                    },
                    onHorizontalDragUpdate: (details) {
                      if (!_isDragging || itemWidth <= 0) return;
                      final deltaIndex = details.delta.dx / itemWidth;
                      setState(() {
                        _pillPos = (_pillPos + deltaIndex).clamp(
                          0.0,
                          (count - 1).toDouble(),
                        );
                      });
                    },
                    onHorizontalDragEnd: (details) {
                      if (!_isDragging) return;
                      _isDragging = false;
                      final vx = details.velocity.pixelsPerSecond.dx;
                      final indexVel = itemWidth > 0 ? vx / itemWidth : 0.0;
                      final projected = _pillPos + (indexVel * 0.08).clamp(-0.45, 0.45);
                      final targetIndex = projected.round().clamp(0, count - 1);

                      if (targetIndex != widget.selectedIndex) {
                        HapticFeedback.selectionClick();
                        widget.onChanged(targetIndex);
                      }
                      _snapToIndex(targetIndex, velocity: indexVel.clamp(-6.0, 6.0));
                    },
                    onHorizontalDragCancel: () {
                      if (!_isDragging) return;
                      _isDragging = false;
                      final targetIndex = _dragStartPillPos.round().clamp(0, count - 1);
                      _snapToIndex(targetIndex);
                    },
                    child: Stack(
                      children: [
                        // Liquid water-drop glass pill (or custom pill color)
                        Positioned(
                          left: _pillPos * itemWidth,
                          top: 0,
                          bottom: 0,
                          width: itemWidth,
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(pillRadius),
                              color: widget.pillColor,
                              gradient: widget.pillColor != null
                                  ? null
                                  : LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: widget.isEmeraldTrack
                                          ? [
                                              Colors.white.withValues(alpha: 0.22),
                                              Colors.white.withValues(alpha: 0.08),
                                            ]
                                          : [
                                              Colors.white.withValues(alpha: isDark ? 0.20 : 0.65),
                                              Colors.white.withValues(alpha: isDark ? 0.05 : 0.20),
                                            ],
                                    ),
                              boxShadow: [
                                if (!widget.isEmeraldTrack && widget.pillColor == null)
                                  BoxShadow(
                                    color: Colors.white.withValues(alpha: isDark ? 0.15 : 0.85),
                                    blurRadius: 8,
                                    spreadRadius: -4,
                                    offset: const Offset(0, -4),
                                  ),
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.08),
                                  blurRadius: 8,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                              border: Border.all(
                                color: widget.pillBorderColor ??
                                    (widget.isEmeraldTrack
                                        ? Colors.white.withValues(alpha: 0.25)
                                        : Colors.white.withValues(alpha: isDark ? 0.28 : 0.90)),
                                width: 1.0,
                              ),
                            ),
                          ),
                        ),
                        // Destinations / Tabs
                        Row(
                          children: List.generate(count, (i) {
                            final item = widget.items[i];
                            final proximity = (1.0 - (_pillPos - i).abs()).clamp(0.0, 1.0);
                            final itemColor = Color.lerp(inactiveColor, activeColor, proximity)!;
                            final fontWeight = proximity > 0.5 ? FontWeight.w600 : FontWeight.w500;

                            return SizedBox(
                              width: itemWidth,
                              height: double.infinity,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () {
                                  if (i != widget.selectedIndex) {
                                    HapticFeedback.lightImpact();
                                    widget.onChanged(i);
                                  }
                                  _snapToIndex(i);
                                },
                                child: Center(
                                  child: item.icon != null
                                      ? Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Transform.scale(
                                              scale: 0.94 + (0.08 * proximity),
                                              child: Icon(
                                                item.icon,
                                                size: 20,
                                                color: itemColor,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              item.label,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: AppTypography.label(
                                                color: itemColor,
                                                fontSize: 13,
                                                fontWeight: fontWeight,
                                              ),
                                            ),
                                          ],
                                        )
                                      : Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            if (item.badgeText != null)
                                              Text(
                                                item.badgeText!,
                                                maxLines: 1,
                                                style: AppTypography.amountCard(
                                                  color: itemColor,
                                                  fontSize: widget.badgeFontSize,
                                                  fontWeight: proximity > 0.5
                                                      ? FontWeight.w700
                                                      : FontWeight.w600,
                                                ),
                                              ),
                                            const SizedBox(height: 2),
                                            Text(
                                              item.label,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: AppTypography.label(
                                                color: itemColor,
                                                fontSize: widget.labelFontSize,
                                                fontWeight: fontWeight,
                                              ),
                                            ),
                                          ],
                                        ),
                                ),
                              ),
                            );
                          }),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );

    if (widget.margin != null) {
      bar = Padding(padding: widget.margin!, child: bar);
    }

    return bar;
  }
}
