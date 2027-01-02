import 'dart:ui';
import 'dart:math' as math;
import 'liquid_backdrop.dart';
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
  int _snapGeneration = 0;
  bool _isDragging = false;
  bool _isPressed = false;
  double _dragStartPillPos = 0.0;

  @override
  void initState() {
    super.initState();
    _pillPos = widget.selectedIndex.toDouble();
    _lensController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 340),
      reverseDuration: const Duration(milliseconds: 380),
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
    final generation = ++_snapGeneration;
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
      if (mounted && !_isDragging && generation == _snapGeneration) {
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
                        Colors.white.withValues(alpha: 0.78),
                        const Color(0xFFDAE9E0).withValues(alpha: 0.72),
                      ]),
          );

    final trackBorder = widget.trackBorderColor ??
        (widget.isEmeraldTrack
            ? Colors.white.withValues(alpha: 0.24)
            : (isDark
                ? Colors.white.withValues(alpha: 0.14)
                : const Color(0xFF1F5E4B).withValues(alpha: 0.10)));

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
    final padInset =
        widget.trackPadding.resolve(Directionality.of(context)).left;
    final pillRadius = (widget.borderRadius - padInset).clamp(10.0, 34.0);

    Widget buildDestinationTrack() {
      return LayoutBuilder(
        builder: (context, constraints) {
          final totalWidth = constraints.maxWidth;
          final avgStepWidth = count > 0 ? totalWidth / count : totalWidth;

          // Compute exact slot lefts/widths (expanding for active pill when enabled)
          final List<double> itemWidths =
              List<double>.filled(count, avgStepWidth);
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
              itemWidths[i] = weightSum > 0
                  ? (weights[i] / weightSum) * totalWidth
                  : avgStepWidth;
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
                _isDragging = true;
                ++_snapGeneration;
                _controller.stop();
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
                        final wiggle =
                            math.sin(_lensController.value * math.pi * 2.6) *
                                    0.028 *
                                    lift +
                                (_isDragging
                                    ? math.sin(_pillPos * math.pi * 2) *
                                        0.028 *
                                        lift
                                    : 0.0);
                        return Transform.rotate(
                          angle: wiggle,
                          child: Transform.scale(
                            scaleX: 1.0 + 0.075 * lift,
                            scaleY: 1.0 + 0.14 * lift,
                            child: CustomPaint(
                              foregroundPainter: LiquidPillRimPainter(
                                radius: pillRadius,
                                darkSurface: isDark || widget.isEmeraldTrack,
                                raised: true,
                                lift: lift,
                              ),
                              child: Stack(
                                fit: StackFit.expand,
                                clipBehavior: Clip.none,
                                children: [
                                  LiquidBackdrop(
                                    radius: pillRadius,
                                    strength: 0.95 + 0.7 * lift,
                                    softness: 0.025,
                                    fallbackBlur: 18,
                                    child: const SizedBox.expand(),
                                  ),
                                  Container(
                                    decoration: BoxDecoration(
                                      borderRadius:
                                          BorderRadius.circular(pillRadius),
                                      color: widget.pillColor,
                                      gradient: widget.pillColor != null
                                          ? null
                                          : LinearGradient(
                                              begin: Alignment.topCenter,
                                              end: Alignment.bottomCenter,
                                              colors: widget.isEmeraldTrack
                                                  ? [
                                                      Colors.white.withValues(
                                                        alpha: 0.26 -
                                                            (0.04 * lift),
                                                      ),
                                                      Colors.white.withValues(
                                                        alpha: 0.14 -
                                                            (0.04 * lift),
                                                      ),
                                                    ]
                                                  : (isDark
                                                      ? [
                                                          Color.lerp(
                                                            const Color(
                                                                0xFF33755D),
                                                            Colors.white,
                                                            0.14 * lift,
                                                          )!
                                                              .withValues(
                                                            alpha: 0.90 -
                                                                (0.24 * lift),
                                                          ),
                                                          const Color(
                                                                  0xFF214E3E)
                                                              .withValues(
                                                            alpha: 0.94 -
                                                                (0.28 * lift),
                                                          ),
                                                        ]
                                                      : [
                                                          Colors.white
                                                              .withValues(
                                                            alpha: 0.80 -
                                                                (0.14 * lift),
                                                          ),
                                                          const Color(
                                                                  0xFFE7F2EC)
                                                              .withValues(
                                                            alpha: 0.68 -
                                                                (0.12 * lift),
                                                          ),
                                                        ]),
                                            ),
                                      border: Border.all(
                                        color: widget.pillBorderColor ??
                                            (lift > 0.02
                                                ? Colors.white.withValues(
                                                    alpha: isDark ||
                                                            widget
                                                                .isEmeraldTrack
                                                        ? 0.55
                                                        : 0.98,
                                                  )
                                                : (widget.isEmeraldTrack
                                                    ? Colors.white
                                                        .withValues(alpha: 0.30)
                                                    : (isDark
                                                        ? Colors.white
                                                            .withValues(
                                                                alpha: 0.22)
                                                        : const Color(
                                                                0xFF1F5E4B)
                                                            .withValues(
                                                                alpha: 0.12)))),
                                        width: 1.0,
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: const Color(0xFF123C2D)
                                              .withValues(
                                            alpha:
                                                isDark || widget.isEmeraldTrack
                                                    ? 0.24 + 0.07 * lift
                                                    : 0.12 + 0.06 * lift,
                                          ),
                                          blurRadius: 6 + 4 * lift,
                                          offset: Offset(0, 2 + lift),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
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
                      final labelProgress =
                          widget.showInactiveLabels || item.icon == null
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
      child: SizedBox(
        height: effectiveHeight,
        child: Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: [
            // Clip only the glass background, not the interactive lens: the
            // latter can stretch and lift beyond the track when held.
            CustomPaint(
              foregroundPainter: LiquidPillRimPainter(
                radius: widget.borderRadius,
                darkSurface: isDark || widget.isEmeraldTrack,
              ),
              child: LiquidBackdrop(
                radius: widget.borderRadius,
                strength: 0.65,
                softness: 0.035,
                fallbackBlur: widget.blur,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: widget.trackColor,
                    gradient: defaultTrackGradient,
                    borderRadius: BorderRadius.circular(widget.borderRadius),
                    border: Border.all(color: trackBorder, width: 1),
                  ),
                ),
              ),
            ),
            Padding(
              padding: widget.trackPadding,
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
          ],
        ),
      ),
    );

    if (widget.margin != null) {
      bar = Padding(padding: widget.margin!, child: bar);
    }

    return bar;
  }
}

/// Paints a curved, directional beveled rim on top of an existing glass
/// surface. Strokes stay inside the rounded silhouette; labels remain crisp.
class LiquidPillRimPainter extends CustomPainter {
  final double radius;
  final bool darkSurface;
  final bool raised;
  final double lift;

  const LiquidPillRimPainter({
    required this.radius,
    required this.darkSurface,
    this.raised = false,
    this.lift = 0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width < 8 || size.height < 8) return;
    final rect = Offset.zero & size;
    final r = radius.clamp(0.0, size.shortestSide / 2);
    RRect rim(double inset) => RRect.fromRectAndRadius(
          rect.deflate(inset),
          Radius.circular((r - inset).clamp(0.0, r)),
        );

    // A darker lower bevel and light upper bevel create curved glass depth,
    // without laying a gradient across the text or icons.
    final shade =
        darkSurface ? const Color(0xFF061D15) : const Color(0xFF487865);
    final bright = Colors.white.withValues(
      alpha: darkSurface ? (raised ? 0.76 : 0.50) : 0.98,
    );
    canvas.drawRRect(
      rim(1.8),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = raised ? 2.8 + lift * 0.5 : 2.2
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            bright,
            bright.withValues(alpha: 0.12),
            shade.withValues(alpha: raised ? 0.24 : 0.13),
            bright.withValues(alpha: darkSurface ? 0.40 : 0.74),
          ],
          stops: const [0.0, 0.38, 0.72, 1.0],
        ).createShader(rect),
    );

    // Fine opposing edge reflections follow the rounded ends of the pill.
    canvas.drawRRect(
      rim(0.65),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.15
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            bright,
            bright.withValues(alpha: 0.10),
            shade.withValues(alpha: raised ? 0.36 : 0.22),
          ],
          stops: const [0, 0.48, 1],
        ).createShader(rect),
    );
  }

  @override
  bool? hitTest(Offset position) => false;

  @override
  bool shouldRepaint(covariant LiquidPillRimPainter oldDelegate) =>
      radius != oldDelegate.radius ||
      darkSurface != oldDelegate.darkSurface ||
      raised != oldDelegate.raised ||
      lift != oldDelegate.lift;
}
