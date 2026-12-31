import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../services/my_cash_service.dart';
import '../utils/app_colors.dart';
import '../utils/app_typography.dart';
import '../utils/fmt.dart';
import 'app_keyboard/app_keyboard.dart';
import 'glass_card.dart';

/// Opens the **My Cash** breakdown bottom sheet.
Future<void> showMyCashBreakdownSheet(
  BuildContext context, {
  required MyCashService service,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _MyCashBreakdownSheet(service: service),
  );
}

/// Opens the **Starting cash** entry bottom sheet using the app's numeric keyboard.
Future<bool?> showStartingCashEntrySheet(
  BuildContext context, {
  required MyCashService service,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _StartingCashEntrySheet(service: service),
  );
}

class _MyCashBreakdownSheet extends StatelessWidget {
  final MyCashService service;

  const _MyCashBreakdownSheet({required this.service});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final media = MediaQuery.of(context);
    final accent = AppColors.accentFor(isDark);
    final inColor = isDark ? const Color(0xFF34D399) : const Color(0xFF1F6E50);
    final inBg =
        isDark ? inColor.withValues(alpha: 0.16) : const Color(0xFFDFEFE6);
    final inLine =
        isDark ? inColor.withValues(alpha: 0.30) : const Color(0xFFCDE2D6);
    final outColor = isDark ? const Color(0xFFF29B8E) : const Color(0xFFD06060);
    final outBg =
        isDark ? outColor.withValues(alpha: 0.16) : const Color(0xFFF5E3E3);
    final outLine =
        isDark ? outColor.withValues(alpha: 0.30) : const Color(0xFFEACFCF);
    final cardFill = isDark
        ? AppColors.surfaceElevatedDark.withValues(alpha: 0.72)
        : const Color(0xFFEBF4EF);
    final dividerColor = isDark
        ? Colors.white.withValues(alpha: 0.12)
        : accent.withValues(alpha: 0.12);

    return AnimatedBuilder(
      animation: service,
      builder: (context, _) {
        final dateLabel =
            DateFormat('EEE, d MMM yyyy').format(service.currentDate);

        return GlassModalSheet(
          borderRadius: 28,
          blur: 22,
          constraints: BoxConstraints(maxHeight: media.size.height * 0.90),
          padding: EdgeInsets.fromLTRB(
            20,
            10,
            20,
            math.max(media.padding.bottom, 18.0),
          ),
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Drag handle
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      color: AppColors.tertiaryText(isDark)
                          .withValues(alpha: 0.40),
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),

                // Header
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'My Cash',
                        style: AppTypography.screenTitle(
                          color: AppColors.primaryText(isDark),
                        ).copyWith(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.pop(context),
                      constraints:
                          const BoxConstraints(minWidth: 40, minHeight: 40),
                      icon: Icon(
                        LucideIcons.x,
                        size: 21,
                        color: AppColors.secondaryText(isDark),
                      ),
                    ),
                  ],
                ),
                Text(
                  dateLabel,
                  style: AppTypography.secondary(
                    color: AppColors.secondaryText(isDark),
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 16),

                // Summary card: Expected cash in hand + Starting cash
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
                  decoration: BoxDecoration(
                    color: cardFill,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.12)
                          : Colors.white.withValues(alpha: 0.85),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: isDark
                                  ? accent.withValues(alpha: 0.18)
                                  : const Color(0xFFD7EBE0),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              LucideIcons.wallet,
                              size: 21,
                              color: accent,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Expected cash in hand',
                                  style: AppTypography.secondary(
                                    color: AppColors.secondaryText(isDark),
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    fmtINR(service.expectedCash),
                                    style: AppTypography.amountHero(
                                      color: service.expectedCash < 0
                                          ? outColor
                                          : (isDark
                                              ? AppColors.primaryText(true)
                                              : const Color(0xFF0A3B2B)),
                                      fontSize: 32,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Divider(height: 1, thickness: 1, color: dividerColor),
                      InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => showStartingCashEntrySheet(
                          context,
                          service: service,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Starting cash',
                                  style: AppTypography.body(
                                    color: AppColors.primaryText(isDark),
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              Text(
                                fmtINR(service.startingCash),
                                style: AppTypography.amountList(
                                  color: AppColors.primaryText(isDark),
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Icon(
                                LucideIcons.pencil,
                                size: 16,
                                color: accent,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                // Money in timeline group
                _FlowTimelineGroup(
                  title: 'Money in',
                  icon: LucideIcons.arrowUp,
                  accentColor: inColor,
                  pillBg: inBg,
                  lineColor: inLine,
                  connectToNextGroup: true,
                  items: [
                    _FlowTimelineItem(
                      label: 'Collections',
                      value: '+ ${fmtINR(service.todayCollections)}',
                      valueColor: inColor,
                    ),
                  ],
                ),

                // Money out timeline group
                _FlowTimelineGroup(
                  title: 'Money out',
                  icon: LucideIcons.arrowDown,
                  accentColor: outColor,
                  pillBg: outBg,
                  lineColor: outLine,
                  connectToNextGroup: false,
                  items: [
                    _FlowTimelineItem(
                      label: 'Loans given',
                      value: '− ${fmtINR(service.todayLoansGiven)}',
                      valueColor: outColor,
                    ),
                    _FlowTimelineItem(
                      label: 'Expenses',
                      value: '− ${fmtINR(service.todayExpenses)}',
                      valueColor: outColor,
                    ),
                    _FlowTimelineItem(
                      label: 'Service cost',
                      value: '− ${fmtINR(service.todayServiceCosts)}',
                      valueColor: outColor,
                    ),
                  ],
                ),

                const SizedBox(height: 18),
                Divider(height: 1, thickness: 1, color: dividerColor),
                const SizedBox(height: 12),

                Row(
                  children: [
                    Icon(
                      LucideIcons.clock,
                      size: 16,
                      color: AppColors.secondaryText(isDark),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Starting cash resets at midnight.',
                        style: AppTypography.secondary(
                          color: AppColors.secondaryText(isDark),
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                SizedBox(
                  height: 54,
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () => showStartingCashEntrySheet(
                      context,
                      service: service,
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                      ),
                      textStyle: AppTypography.label(
                        color: Colors.white,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    child: const Text('Edit starting cash'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _FlowTimelineItem {
  final String label;
  final String value;
  final Color valueColor;

  const _FlowTimelineItem({
    required this.label,
    required this.value,
    required this.valueColor,
  });
}

class _FlowTimelineGroup extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color accentColor;
  final Color pillBg;
  final Color lineColor;
  final bool connectToNextGroup;
  final List<_FlowTimelineItem> items;

  const _FlowTimelineGroup({
    required this.title,
    required this.icon,
    required this.accentColor,
    required this.pillBg,
    required this.lineColor,
    required this.connectToNextGroup,
    required this.items,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const double gutterWidth = 30.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Group header row: circular arrow icon + tinted section pill
        Row(
          children: [
            Container(
              width: gutterWidth,
              height: gutterWidth,
              decoration: BoxDecoration(
                color: pillBg,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 15, color: accentColor),
            ),
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: pillBg,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                title,
                style: AppTypography.label(
                  color: isDark
                      ? AppColors.primaryText(true)
                      : const Color(0xFF23302A),
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),

        // Indented items with vertical timeline rail, branch tick, and dot
        for (int i = 0; i < items.length; i++)
          _FlowTimelineRow(
            item: items[i],
            gutterWidth: gutterWidth,
            lineColor: lineColor,
            dotColor: isDark ? accentColor.withValues(alpha: 0.72) : lineColor,
            drawBottomRail: i < items.length - 1 || connectToNextGroup,
            extraBottomSpace:
                i == items.length - 1 && connectToNextGroup ? 10.0 : 0.0,
          ),
      ],
    );
  }
}

class _FlowTimelineRow extends StatelessWidget {
  final _FlowTimelineItem item;
  final double gutterWidth;
  final Color lineColor;
  final Color dotColor;
  final bool drawBottomRail;
  final double extraBottomSpace;

  const _FlowTimelineRow({
    required this.item,
    required this.gutterWidth,
    required this.lineColor,
    required this.dotColor,
    required this.drawBottomRail,
    required this.extraBottomSpace,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final rowHeight = 36.0 + extraBottomSpace;

    return SizedBox(
      height: rowHeight,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: gutterWidth,
            child: CustomPaint(
              painter: _TimelineNodePainter(
                lineColor: lineColor,
                dotColor: dotColor,
                drawBottomRail: drawBottomRail,
                nodeY: 18.0,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: extraBottomSpace),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.body(
                    color: AppColors.primaryText(isDark),
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Padding(
            padding: EdgeInsets.only(bottom: extraBottomSpace),
            child: Align(
              alignment: Alignment.centerRight,
              child: Text(
                item.value,
                textAlign: TextAlign.right,
                style: AppTypography.amountList(
                  color: item.valueColor,
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TimelineNodePainter extends CustomPainter {
  final Color lineColor;
  final Color dotColor;
  final bool drawBottomRail;
  final double nodeY;

  const _TimelineNodePainter({
    required this.lineColor,
    required this.dotColor,
    required this.drawBottomRail,
    required this.nodeY,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final centerX = size.width / 2;
    final paint = Paint()
      ..color = lineColor
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;

    // Top vertical rail connecting from header/previous row to this node
    canvas.drawLine(Offset(centerX, 0), Offset(centerX, nodeY), paint);

    // Bottom vertical rail if more rows follow
    if (drawBottomRail) {
      canvas.drawLine(
        Offset(centerX, nodeY),
        Offset(centerX, size.height),
        paint,
      );
    }

    // Horizontal branch tick toward row label
    canvas.drawLine(
      Offset(centerX, nodeY),
      Offset(size.width - 4, nodeY),
      paint,
    );

    // Dot marker
    final dotPaint = Paint()..color = dotColor;
    canvas.drawCircle(Offset(size.width - 2, nodeY), 3.6, dotPaint);
  }

  @override
  bool shouldRepaint(_TimelineNodePainter oldDelegate) {
    return oldDelegate.lineColor != lineColor ||
        oldDelegate.dotColor != dotColor ||
        oldDelegate.drawBottomRail != drawBottomRail ||
        oldDelegate.nodeY != nodeY;
  }
}

class _StartingCashEntrySheet extends StatefulWidget {
  final MyCashService service;

  const _StartingCashEntrySheet({required this.service});

  @override
  State<_StartingCashEntrySheet> createState() =>
      _StartingCashEntrySheetState();
}

class _StartingCashEntrySheetState extends State<_StartingCashEntrySheet> {
  late final TextEditingController _amountCtrl;
  final FocusNode _amountFocus = FocusNode();
  String? _errorText;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final initial = widget.service.isSet ? widget.service.startingCash : null;
    _amountCtrl = TextEditingController(
      text: initial == null
          ? ''
          : (initial % 1 == 0 ? initial.toInt().toString() : '$initial'),
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _amountFocus.requestFocus();
    });
  }

  @override
  void dispose() {
    AppKeyboardController.instance.detach(_amountFocus);
    _amountFocus.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  void _dismissKeyboard() {
    _amountFocus.unfocus();
    AppKeyboardController.instance.hide();
  }

  Future<void> _save() async {
    final raw = _amountCtrl.text.trim().replaceAll(',', '');
    if (raw.isEmpty) {
      setState(() => _errorText = 'Enter an amount (0 is allowed)');
      return;
    }
    final parsed = double.tryParse(raw);
    if (parsed == null) {
      setState(() => _errorText = 'Enter a valid number');
      return;
    }
    if (parsed < 0) {
      setState(() => _errorText = 'Amount cannot be negative');
      return;
    }

    setState(() {
      _errorText = null;
      _saving = true;
    });

    try {
      await widget.service.setStartingCash(parsed);
      _dismissKeyboard();
      if (mounted) {
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _errorText = 'Could not save amount';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final media = MediaQuery.of(context);
    final accent = AppColors.accentFor(isDark);

    return GlassModalSheet(
      borderRadius: 24,
      blur: 20,
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        media.viewInsets.bottom + math.max(media.padding.bottom, 16.0),
      ),
      child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: AppColors.tertiaryText(isDark).withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            Text(
              'Starting cash',
              style: AppTypography.screenTitle(
                color: AppColors.primaryText(isDark),
              ).copyWith(
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Enter the cash you are carrying before collection.',
              style: AppTypography.secondary(
                color: AppColors.secondaryText(isDark),
                fontSize: 13.5,
              ),
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : Colors.white.withValues(alpha: 0.72),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: _errorText != null
                      ? AppColors.errorFor(isDark)
                      : accent.withValues(alpha: 0.35),
                  width: 1.2,
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    '₹',
                    style: AppTypography.amountHero(
                      color: accent,
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: AppTextFormField(
                      controller: _amountCtrl,
                      focusNode: _amountFocus,
                      keyboardType: AppKeyboardType.number,
                      textInputAction: AppKeyboardAction.done,
                      autofocus: true,
                      onChanged: (_) {
                        if (_errorText != null) {
                          setState(() => _errorText = null);
                        }
                      },
                      onFieldSubmitted: _save,
                      style: AppTypography.amountHero(
                        color: AppColors.primaryText(isDark),
                        fontSize: 28,
                        fontWeight: FontWeight.w700,
                      ),
                      decoration: InputDecoration(
                        hintText: '0',
                        hintStyle: AppTypography.amountHero(
                          color: AppColors.tertiaryText(isDark),
                          fontSize: 28,
                          fontWeight: FontWeight.w600,
                        ),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_errorText != null) ...[
              const SizedBox(height: 8),
              Text(
                _errorText!,
                style: AppTypography.secondary(
                  color: AppColors.errorFor(isDark),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _saving
                        ? null
                        : () {
                            _dismissKeyboard();
                            Navigator.pop(context, false);
                          },
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: _saving ? null : _save,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                    child: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('Save amount'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
