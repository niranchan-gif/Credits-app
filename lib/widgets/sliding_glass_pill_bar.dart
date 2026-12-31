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

/// Reusable liquid-glass sliding pill bar supporting tap, horizontal drag,
/// optional expanding horizontal active pill (icon + label), optional
/// active-only labels, and an optional inline trailing action.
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
  final bool showInactiveLabels;
  final bool expandActivePill;
  final Widget? trailingAction;

  const SlidingGlassPillBar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onChanged,
    this.height = 62,
    this.borderRadius = 28,
    this.blur = 20,
    this.margin,
    this.trackPadding = const EdgeInsets.all(5),
    this.trackColor,
    this.trackBorderColor,
    this.pillColor,
    this.pillBorderColor,
    this.activeColor,
    this.inactiveColor,
    this.badgeFontSize = 16.5,
    this.labelFontSize = 13.0,
    this.isEmeraldTrack = false,
    this.showInactiveLabels = true,
    this.expandActivePill = false,
    this.trailingAction,
  });

  @override
  State<SlidingGlassPillBar> createState() => _SlidingGlassPillBarState();
}

class _SlidingGlassPillBarState extends State<SlidingGlassPillBar>
    with TickerProviderStateMixin {
  late final AnimationController _controller;
  late final AnimationController _lensController;
  late double _pillPos;
  bool _isDragging = false;
  bool _isPressed = false;
  double _dragStartPillPos = 0.0;

  @override
  void initState() {
    super.initState();
    _pillPos = widget.selectedIndex.toDouble();
    _lensController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
      reverseDuration: const Duration(milliseconds: 260),
    );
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

  void _setLensActive(bool active) {
    final disableAnim = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (disableAnim) {
      _lensController.value = 0.0;
      return;
    }
    if (active) {
      _lensController.forward();
    } else {
      _lensController.reverse();
    }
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
    _lensController.dispose();
    super.dispose();
  }

  void _snapToIndex(int index, {double velocity = 0.0}) {
    final target =
        index.toDouble().clamp(0.0, (widget.items.length - 1).toDouble());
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

    final Gradient? defaultTrackGradient = widget.trackColor != null
        ? null
        : LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: widget.isEmeraldTrack
                ? (isDark
                    ? [
                        const Color(0xFF1E5240).withValues(alpha: 0.84),
                        const Color(0xFF123327).withValues(alpha: 0.90),
                      ]
                    : [
                        const Color(0xFF236652).withValues(alpha: 0.86),
                        const Color(0xFF164336).withValues(alpha: 0.92),
                      ])
                : (isDark
                    ? [
                        const Color(0xFF1D362D).withValues(alpha: 0.72),
                        const Color(0xFF13251E).withValues(alpha: 0.80),
                      ]
                    : [
                        const Color(0xFFD7E6DE).withValues(alpha: 0.88),
                        const Color(0xFFC5DACF).withValues(alpha: 0.82),
                      ]),
          );

    final trackBorder = widget.trackBorderColor ??
        (widget.isEmeraldTrack
            ? Colors.white.withValues(alpha: 0.24)
            : (isDark
                ? Colors.white.withValues(alpha: 0.14)
                : const Color(0xFF1F5E4B).withValues(alpha: 0.16)));

    final activeColor = widget.activeColor ??
        (widget.isEmeraldTrack
            ? Colors.white
            : (isDark
                ? Colors.white
                : (widget.expandActivePill
                    ? AppColors.textPrimary
                    : AppColors.accent)));

    final inactiveColor = widget.inactiveColor ??
        (widget.isEmeraldTrack
            ? Colors.white.withValues(alpha: 0.74)
            : (isDark
                ? const Color(0xFFB3C7BD)
                : (widget.expandActivePill
                    ? const Color(0xFF4B5E55)
                    : const Color(0xFF355046))));

    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final effectiveHeight =
        widget.height + ((textScale - 1.0).clamp(0.0, 0.8) * 16.0);
    final padInset = widget.trackPadding.resolve(Directionality.of(context)).left;
    final pillRadius = (widget.borderRadius - padInset).clamp(10.0, 34.0);

    Widget buildDestinationTrack() {
      return LayoutBuilder(
        builder: (context, constraints) {
          final totalWidth = constraints.maxWidth;
          final avgStepWidth = count > 0 ? totalWidth / count : totalWidth;

          // Compute exact slot lefts/widths (expanding for active pill when enabled)
          final List<double> itemWidths = List<double>.filled(count, avgStepWidth);
          final List<double> itemLefts = List<double>.filled(count, 0.0);

          if (widget.expandActivePill && count > 0) {
            const extraWeight = 0.95;
            final weights = List<double>.generate(count, (i) {
              final p = (1.0 - (_pillPos - i).abs()).clamp(0.0, 1.0);
              return 1.0 + (extraWeight * p);
            });
            final weightSum = weights.fold<double>(0.0, (a, b) => a + b);
            double cursor = 0.0;
            for (int i = 0; i < count; i++) {
              itemLefts[i] = cursor;
              itemWidths[i] =
                  weightSum > 0 ? (weights[i] / weightSum) * totalWidth : avgStepWidth;
              cursor += itemWidths[i];
            }
          } else {
            for (int i = 0; i < count; i++) {
              itemLefts[i] = i * avgStepWidth;
            }
          }

          final double pillLeft;
          final double pillWidth;
          if (widget.expandActivePill && count > 0) {
            final lo = _pillPos.floor().clamp(0, count - 1);
            final hi = _pillPos.ceil().clamp(0, count - 1);
            final t = (_pillPos - lo).clamp(0.0, 1.0);
            pillLeft = lerpDouble(itemLefts[lo], itemLefts[hi], t)!;
            pillWidth = lerpDouble(itemWidths[lo], itemWidths[hi], t)!;
          } else {
            pillLeft = _pillPos * avgStepWidth;
            pillWidth = avgStepWidth;
          }

          return Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: (_) {
              if (!_isPressed) {
                setState(() => _isPressed = true);
                _setLensActive(true);
              }
            },
            onPointerUp: (_) {
              if (_isPressed && !_isDragging) {
                setState(() => _isPressed = false);
                _setLensActive(false);
              }
            },
            onPointerCancel: (_) {
              if (_isPressed && !_isDragging) {
                setState(() => _isPressed = false);
                _setLensActive(false);
              }
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onHorizontalDragStart: (details) {
                _controller.stop();
                _isDragging = true;
                _dragStartPillPos = _pillPos;
                _setLensActive(true);
              },
              onHorizontalDragUpdate: (details) {
                if (!_isDragging || avgStepWidth <= 0) return;
                final deltaIndex = details.delta.dx / avgStepWidth;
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
                _isPressed = false;
                _setLensActive(false);
                final vx = details.velocity.pixelsPerSecond.dx;
                final indexVel = avgStepWidth > 0 ? vx / avgStepWidth : 0.0;
                final projected =
                    _pillPos + (indexVel * 0.08).clamp(-0.45, 0.45);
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
                _isPressed = false;
                _setLensActive(false);
                final targetIndex =
                    _dragStartPillPos.round().clamp(0, count - 1);
                _snapToIndex(targetIndex);
              },
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  // Liquid GlassLens active sliding pill
                  Positioned(
                    left: pillLeft,
                    top: 0,
                    bottom: 0,
                    width: pillWidth,
                    child: AnimatedBuilder(
                      animation: _lensController,
                      builder: (context, child) {
                        final lift = Curves.easeOutCubic.transform(
                          _lensController.value,
                        );
                        final lensScale = 1.0 + (0.036 * lift);
                        return Transform.scale(
                          scale: lensScale,
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(pillRadius),
                              color: widget.pillColor,
                              gradient: widget.pillColor != null
                                  ? null
                                  : LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: widget.isEmeraldTrack
                                          ? [
                                              Colors.white.withValues(
                                                alpha: 0.26 - (0.04 * lift),
                                              ),
                                              Colors.white.withValues(
                                                alpha: 0.14 - (0.04 * lift),
                                              ),
                                            ]
                                          : (isDark
                                              ? [
                                                  Color.lerp(
                                                    const Color(0xFF33755D),
                                                    Colors.white,
                                                    0.14 * lift,
                                                  )!.withValues(
                                                    alpha: 0.90 - (0.24 * lift),
                                                  ),
                                                  const Color(0xFF214E3E)
                                                      .withValues(
                                                    alpha: 0.94 - (0.28 * lift),
                                                  ),
                                                ]
                                              : [
                                                  Colors.white.withValues(
                                                    alpha: 0.98 - (0.14 * lift),
                                                  ),
                                                  Colors.white.withValues(
                                                    alpha: 0.92 - (0.16 * lift),
                                                  ),
                                                ]),
                                    ),
                              border: Border.all(
                                color: widget.pillBorderColor ??
                                    (lift > 0.02
                                        ? Colors.white.withValues(
                                            alpha: isDark || widget.isEmeraldTrack
                                                ? 0.55
                                                : 0.98,
                                          )
                                        : (widget.isEmeraldTrack
                                            ? Colors.white.withValues(alpha: 0.30)
                                            : (isDark
                                                ? Colors.white.withValues(alpha: 0.22)
                                                : const Color(0xFF1F5E4B).withValues(alpha: 0.12)))),
                                width: 1.0,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),

                  // Destinations / Tabs
                  Row(
                    children: List.generate(count, (i) {
                      final item = widget.items[i];
                      final proximity =
                          (1.0 - (_pillPos - i).abs()).clamp(0.0, 1.0);
                      final itemColor =
                          Color.lerp(inactiveColor, activeColor, proximity)!;
                      final fontWeight =
                          proximity > 0.5 ? FontWeight.w600 : FontWeight.w500;
                      final showLabel = widget.showInactiveLabels ||
                          (item.icon == null) ||
                          proximity > 0.18;
                      final labelProgress = widget.showInactiveLabels ||
                              item.icon == null
                          ? 1.0
                          : ((proximity - 0.18) / 0.82).clamp(0.0, 1.0);

                      Widget itemContent;
                      if (item.icon == null) {
                        itemContent = Column(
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
                        );
                      } else if (widget.expandActivePill) {
                        // Horizontal expanding pill (icon + revealed label side-by-side)
                        itemContent = Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Icon(
                              item.icon,
                              size: 20,
                              color: itemColor,
                            ),
                            if (showLabel)
                              ClipRect(
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  widthFactor: labelProgress,
                                  child: Opacity(
                                    opacity: labelProgress,
                                    child: Padding(
                                      padding: const EdgeInsets.only(left: 6),
                                      child: Text(
                                        item.label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTypography.label(
                                          color: itemColor,
                                          fontSize: widget.labelFontSize,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        );
                      } else {
                        itemContent = Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Transform.scale(
                              scale: 0.95 + (0.07 * proximity),
                              child: Icon(
                                item.icon,
                                size: 20,
                                color: itemColor,
                              ),
                            ),
                            if (showLabel)
                              ClipRect(
                                child: Align(
                                  alignment: Alignment.topCenter,
                                  heightFactor: labelProgress,
                                  child: Opacity(
                                    opacity: labelProgress,
                                    child: Padding(
                                      padding: const EdgeInsets.only(top: 2),
                                      child: Text(
                                        item.label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTypography.label(
                                          color: itemColor,
                                          fontSize: widget.labelFontSize,
                                          fontWeight: fontWeight,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        );
                      }

                      Widget cell = SizedBox(
                        width: itemWidths[i],
                        height: double.infinity,
                        child: Semantics(
                          button: true,
                          selected: i == widget.selectedIndex,
                          label: item.label,
                          excludeSemantics: true,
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
                              child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 6),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: itemContent,
                                ),
                              ),
                            ),
                          ),
                        ),
                      );

                      if (!widget.showInactiveLabels &&
                          item.icon != null &&
                          i != widget.selectedIndex) {
                        cell = Tooltip(
                          message: item.label,
                          child: cell,
                        );
                      }

                      return cell;
                    }),
                  ),
                ],
              ),
            ),
          );
        },
      );
    }

    Widget bar = RepaintBoundary(
      child: AnimatedBuilder(
        animation: _lensController,
        builder: (context, child) {
          final press = Curves.easeOutCubic.transform(_lensController.value);
          return Transform.scale(
            scale: 1.0 - (0.008 * press),
            child: child,
          );
        },
        child: ClipRRect(
          borderRadius: BorderRadius.circular(widget.borderRadius),
          child: BackdropFilter(
            filter: ImageFilter.blur(
              sigmaX: widget.blur,
              sigmaY: widget.blur,
              tileMode: TileMode.decal,
            ),
            child: Container(
              height: effectiveHeight,
              padding: widget.trackPadding,
              decoration: BoxDecoration(
                color: widget.trackColor,
                gradient: defaultTrackGradient,
                borderRadius: BorderRadius.circular(widget.borderRadius),
                border: Border.all(color: trackBorder, width: 1.0),
              ),
              child: widget.trailingAction == null
                  ? buildDestinationTrack()
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: buildDestinationTrack()),
                        const SizedBox(width: 6),
                        widget.trailingAction!,
                      ],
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
